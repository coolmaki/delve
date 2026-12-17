const std = @import("std");

const AbstractSyntaxTree = @import("ast.zig").AbstractSyntaxTree;
const Node = @import("ast.zig").Node;
const NodeKind = @import("ast.zig").NodeKind;
const NodeRange = @import("ast.zig").NodeRange;

const errors = @import("errors.zig");
const SyntaxError = errors.SyntaxError;
const SyntaxErrorDetails = errors.SyntaxErrorDetails;

const tokens = @import("tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.TokenKind;

// ------------------------------------------------------------
// public
// ------------------------------------------------------------

pub fn parse(ast: *AbstractSyntaxTree, comptime debug: bool) !void {
    var parser = Parser.init(ast);
    defer parser.deinit();

    ast.root = parseProgram(&parser) catch {
        return;
    };

    if (debug) {
        const root = ast.nodes.get(ast.root);
        const root_start = root.children.start;
        const root_end = root_start + root.children.len;
        for (root_start..root_end) |i| {
            const node = ast.node_references.items[i];
            parser.printNode(node, 0);
        }
    }
}

pub fn parseSingleExpression(ast: *AbstractSyntaxTree, comptime debug: bool) !void {
    var parser = Parser.init(ast);
    defer parser.deinit();

    ast.root = try parseOrExpr(&parser);

    if (debug) {
        parser.printNode(ast.root, 0);
    }
}

// ------------------------------------------------------------
// parser
// ------------------------------------------------------------

const Parser = struct {
    ast: *AbstractSyntaxTree,
    token_index: u32,
    scratch: std.ArrayList(Node.Index),

    fn printNode(parser: *Parser, node_index: Node.Index, depth: u8) void {
        const node = parser.ast.nodes.get(node_index);
        const token = parser.ast.tokens.get(node.token);
        const token_str = parser.ast.source[token.start..token.end];

        switch (depth) {
            0 => std.debug.print("{s}:({s})\n", .{ @tagName(node.kind), token_str }),
            1 => std.debug.print("  {s}:({s})\n", .{ @tagName(node.kind), token_str }),
            2 => std.debug.print("    {s}:({s})\n", .{ @tagName(node.kind), token_str }),
            3 => std.debug.print("      {s}:({s})\n", .{ @tagName(node.kind), token_str }),
            4 => std.debug.print("        {s}:({s})\n", .{ @tagName(node.kind), token_str }),
            else => std.debug.print("          {s}:({s})\n", .{ @tagName(node.kind), token_str }),
        }

        if (node.children.len > 0) {
            const children_start = node.children.start;
            const children_end = children_start + node.children.len;
            const children = parser.ast.node_references.items[children_start..children_end];
            for (children) |i| {
                parser.printNode(i, depth + 1);
            }
        }
    }

    pub fn init(ast: *AbstractSyntaxTree) Parser {
        return Parser{
            .ast = ast,
            .token_index = 0,
            .scratch = .empty,
        };
    }

    pub fn deinit(parser: *Parser) void {
        parser.scratch.deinit(parser.ast.gpa);
    }

    pub fn addToScratch(parser: *Parser, node: Node.Index) SyntaxError!void {
        parser.scratch.append(parser.ast.gpa, node) catch return parser.fail(SyntaxError.OutOfMemory);
    }

    pub fn peek(parser: *const Parser) TokenKind {
        return if (parser.token_index < parser.ast.tokens.len)
            parser.ast.tokens.items(.kind)[parser.token_index]
        else
            .eof;
    }

    pub fn isEof(parser: *const Parser) bool {
        return parser.peek() == .eof;
    }

    pub fn consume(parser: *Parser) Token.Index {
        const current = parser.token_index;

        while (parser.token_index < parser.ast.tokens.len) {
            parser.token_index += 1;
            const token = parser.peek();
            if (token.category() != .special) {
                break;
            }
        }

        return current;
    }

    pub fn consumeIfEqual(parser: *Parser, kind: TokenKind) ?Token.Index {
        return if (parser.peek() == kind) parser.consume() else null;
    }

    pub fn fail(parser: *Parser, kind: SyntaxError) SyntaxError {
        const e = SyntaxErrorDetails{ .kind = kind, .token = parser.consume() };
        parser.ast.errors.append(parser.ast.gpa, e) catch unreachable;
        return kind;
    }
};

// ------------------------------------------------------------
// helpers
// ------------------------------------------------------------

const ParseNodeFn = *const fn (*Parser) SyntaxError!Node.Index;

const ParseStepTag = enum {
    parse_node,
    parse_node_while,
    consume_main_token,
    consume_token,
    add_left,
};

const ParseStep = union(ParseStepTag) {
    parse_node: ParseNodeFn,
    parse_node_while: struct { parse_node: ParseNodeFn, terminator: TokenKind },
    consume_main_token: TokenKind,
    consume_token: TokenKind,
    add_left: Token.Index,
};

fn parseNode(parser: *Parser, kind: NodeKind, steps: anytype) !Node.Index {
    const scratch_top = parser.scratch.items.len;
    defer parser.scratch.shrinkRetainingCapacity(scratch_top);

    var main_token: Token.Index = 0;

    inline for (steps) |parse_step| {
        switch (parse_step) {
            .consume_main_token => |token| {
                if (parser.consumeIfEqual(token)) |i| {
                    main_token = i;
                } else {
                    return parser.fail(SyntaxError.UnexpectedToken);
                }
            },
            .consume_token => |token| {
                if (parser.consumeIfEqual(token)) |_| {
                    // token consumed: do nothing
                } else {
                    return parser.fail(SyntaxError.UnexpectedToken);
                }
            },
            .parse_node => |parse_node| {
                const node = try parse_node(parser);
                try parser.addToScratch(node);
            },
            .parse_node_while => |x| {
                while (parser.peek() != x.terminator) {
                    const node = try x.parse_node(parser);
                    try parser.addToScratch(node);
                }
            },
            .add_left => |left| {
                try parser.addToScratch(left);
            },
        }
    }

    const references = try parser.ast.addNodeReferences(parser.scratch.items[scratch_top..]);

    const node = Node{
        .token = main_token,
        .kind = kind,
        .children = references,
    };

    return try parser.ast.addNode(node);
}

const MapOpFn = *const fn (TokenKind) ?NodeKind;

fn parseBinaryRecursiveExpr(parser: *Parser, map_op: MapOpFn, parse_child: ParseNodeFn) SyntaxError!Node.Index {
    var left = try parse_child(parser);

    while (true) {
        const op = parser.peek();
        const maybeExpr = map_op(op);
        left = if (maybeExpr) |expr| try createBinaryExpression(parser, left, op, expr, parse_child) else return left;
    }

    unreachable;
}

fn parseBinaryOptionalExpr(parser: *Parser, map_op: MapOpFn, parse_child: ParseNodeFn) SyntaxError!Node.Index {
    const left = try parse_child(parser);
    const op = parser.peek();
    const maybeExpr = map_op(op);
    return if (maybeExpr) |expr| try createBinaryExpression(parser, left, op, expr, parse_child) else return left;
}

fn createBinaryExpression(parser: *Parser, left: Node.Index, op: TokenKind, expr_kind: NodeKind, parse_right: ParseNodeFn) SyntaxError!Node.Index {
    const node = try parseNode(parser, expr_kind, .{
        ParseStep{ .add_left = left },
        ParseStep{ .consume_main_token = op },
        ParseStep{ .parse_node = parse_right },
    });

    return node;
}

// ------------------------------------------------------------
// expressions
// ------------------------------------------------------------

fn parseExpr(parser: *Parser) SyntaxError!Node.Index {
    return parseOrExpr(parser);
}

fn parsePrimaryExpr(parser: *Parser) SyntaxError!Node.Index {
    return switch (parser.peek()) {
        .l_paren => parseGroup(parser),
        .identifier => parseNode(parser, .variable, .{ParseStep{ .consume_main_token = .identifier }}),
        .int => parseNode(parser, .int_literal, .{ParseStep{ .consume_main_token = .int }}),
        .float => parseNode(parser, .float_literal, .{ParseStep{ .consume_main_token = .float }}),
        .true => parseNode(parser, .bool_literal, .{ParseStep{ .consume_main_token = .true }}),
        .false => parseNode(parser, .bool_literal, .{ParseStep{ .consume_main_token = .false }}),
        else => parser.fail(SyntaxError.UnexpectedToken),
    };
}

fn parseGroup(parser: *Parser) SyntaxError!Node.Index {
    return try parseNode(parser, .group, .{
        ParseStep{ .consume_main_token = .l_paren },
        ParseStep{ .parse_node = &parseOrExpr },
        ParseStep{ .consume_token = .r_paren },
    });
}

// ------------------------------------------------------------
// numeric
// ------------------------------------------------------------

fn parseAddExpr(parser: *Parser) SyntaxError!Node.Index {
    return try parseBinaryRecursiveExpr(parser, mapAddOp, parseMulExpr);
}

fn mapAddOp(op: TokenKind) ?NodeKind {
    return switch (op) {
        .plus => .add,
        .minus => .sub,
        else => null,
    };
}

fn parseMulExpr(parser: *Parser) SyntaxError!Node.Index {
    return parseBinaryRecursiveExpr(parser, mapMulOp, parseNegExpr);
}

fn mapMulOp(op: TokenKind) ?NodeKind {
    return switch (op) {
        .star => .mul,
        .slash => .div,
        .percent => .mod,
        else => null,
    };
}

fn parseNegExpr(parser: *Parser) SyntaxError!Node.Index {
    return switch (parser.peek()) {
        .minus => parseNode(parser, .negate, .{
            ParseStep{ .consume_main_token = .minus },
            ParseStep{ .parse_node = &parsePrimaryExpr },
        }),
        else => parsePrimaryExpr(parser),
    };
}

// ------------------------------------------------------------
// logic
// ------------------------------------------------------------

fn parseOrExpr(parser: *Parser) SyntaxError!Node.Index {
    return try parseBinaryRecursiveExpr(parser, mapOrOp, parseAndExpr);
}

fn mapOrOp(op: TokenKind) ?NodeKind {
    return switch (op) {
        .@"or" => .@"or",
        else => null,
    };
}

fn parseAndExpr(parser: *Parser) SyntaxError!Node.Index {
    return parseBinaryRecursiveExpr(parser, mapAndOp, parseNotExpr);
}

fn mapAndOp(op: TokenKind) ?NodeKind {
    return switch (op) {
        .@"and" => .@"and",
        else => null,
    };
}

fn parseNotExpr(parser: *Parser) SyntaxError!Node.Index {
    return switch (parser.peek()) {
        .not => parseNode(parser, .not, .{
            ParseStep{ .consume_main_token = .not },
            ParseStep{ .parse_node = &parseEqExpr },
        }),
        else => parseEqExpr(parser),
    };
}

fn parseEqExpr(parser: *Parser) SyntaxError!Node.Index {
    return try parseBinaryOptionalExpr(parser, mapEqOp, parseRelExpr);
}

fn mapEqOp(op: TokenKind) ?NodeKind {
    return switch (op) {
        .eq_eq => .eql,
        .bang_eq => .neq,
        else => null,
    };
}

fn parseRelExpr(parser: *Parser) SyntaxError!Node.Index {
    return parseBinaryOptionalExpr(parser, mapRelOp, parseAddExpr);
}

fn mapRelOp(op: TokenKind) ?NodeKind {
    return switch (op) {
        .lt => .lt,
        .lte => .lte,
        .gt => .gt,
        .gte => .gte,
        else => null,
    };
}

// ------------------------------------------------------------
// statements
// ------------------------------------------------------------

fn parseProgram(parser: *Parser) SyntaxError!Node.Index {
    const step = comptime ParseStep{
        .parse_node_while = .{
            .parse_node = &parseStatement,
            .terminator = .eof,
        },
    };

    return parseNode(parser, .program, .{step});
}

fn parseStatement(parser: *Parser) SyntaxError!Node.Index {
    return try switch (parser.peek()) {
        .print => parsePrint(parser),
        .val => parseAssignment(parser),
        else => parser.fail(SyntaxError.UnexpectedToken),
    };
}

fn parseAssignment(parser: *Parser) SyntaxError!Node.Index {
    return try parseNode(parser, .assign, .{
        ParseStep{ .consume_token = .val },
        ParseStep{ .consume_main_token = .identifier },
        ParseStep{ .consume_token = .eq },
        ParseStep{ .parse_node = &parseAddExpr },
        ParseStep{ .consume_token = .semicolon },
    });
}

fn parsePrint(parser: *Parser) SyntaxError!Node.Index {
    return try parseNode(parser, .print, .{
        ParseStep{ .consume_main_token = .print },
        ParseStep{ .parse_node = &parseAddExpr },
        ParseStep{ .consume_token = .semicolon },
    });
}
