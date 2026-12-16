const std = @import("std");
const AbstractSyntaxTree = @import("ast.zig").AbstractSyntaxTree;
const errors = @import("errors.zig");
const SyntaxErrorKind = errors.SyntaxErrorKind;
const SyntaxError = errors.SyntaxError;
const Node = @import("ast.zig").Node;
const NodeKind = @import("ast.zig").NodeKind;
const NodeRange = @import("ast.zig").NodeRange;
const tokens = @import("tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.Kind;

pub fn parse(ast: *AbstractSyntaxTree, comptime debug: bool) !void {
    var parser = Parser.init(ast);
    defer parser.deinit();

    ast.root = parseRoot(&parser) catch {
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

    ast.root = try parseAdditiveExpression(&parser);

    if (debug) {
        parser.printNode(ast.root, 0);
    }
}

const Parser = struct {
    ast: *AbstractSyntaxTree,
    token_index: u32,
    scratch: std.ArrayList(Node.Index),

    fn printNode(self: *Parser, node_index: Node.Index, depth: u8) void {
        const node = self.ast.nodes.get(node_index);
        const token = self.ast.tokens.get(node.token);
        const token_str = self.ast.source[token.start..token.end];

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
            const children = self.ast.node_references.items[children_start..children_end];
            for (children) |i| {
                self.printNode(i, depth + 1);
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

    pub fn deinit(self: *Parser) void {
        self.scratch.deinit(self.ast.gpa);
    }

    pub fn addToScratch(self: *Parser, node: Node.Index) SyntaxErrorKind!void {
        self.scratch.append(self.ast.gpa, node) catch return self.fail(SyntaxErrorKind.OutOfMemory);
    }

    pub fn peek(self: *const Parser) TokenKind {
        return if (self.token_index < self.ast.tokens.len)
            self.ast.tokens.items(.kind)[self.token_index]
        else
            .eof;
    }

    pub fn isEof(self: *const Parser) bool {
        return self.peek() == .eof;
    }

    pub fn consume(self: *Parser) Token.Index {
        const current = self.token_index;

        while (self.token_index < self.ast.tokens.len) {
            self.token_index += 1;
            const token = self.peek();
            if (token.category() != .special) {
                break;
            }
        }

        return current;
    }

    pub fn consumeIfEqual(self: *Parser, kind: TokenKind) ?Token.Index {
        return if (self.peek() == kind) self.consume() else null;
    }

    pub fn fail(self: *Parser, kind: SyntaxErrorKind) SyntaxErrorKind {
        const e = SyntaxError{ .kind = kind, .token = self.consume() };
        self.ast.errors.append(self.ast.gpa, e) catch unreachable;
        return kind;
    }
};

const ParseNodeFn = *const fn (*Parser) SyntaxErrorKind!Node.Index;

const ParseStepKind = enum {
    parse_node,
    parse_node_while,
    consume_main_token,
    consume_token,
    add_left,
};

const ParseStep = union(ParseStepKind) {
    parse_node: ParseNodeFn,
    parse_node_while: struct { parse_node: ParseNodeFn, terminator: TokenKind },
    consume_main_token: TokenKind,
    consume_token: TokenKind,
    add_left: Token.Index,
};

fn parseNode(self: *Parser, kind: NodeKind, steps: anytype) !Node.Index {
    const scratch_top = self.scratch.items.len;
    defer self.scratch.shrinkRetainingCapacity(scratch_top);

    var main_token: Token.Index = 0;

    inline for (steps) |parse_step| {
        switch (parse_step) {
            .consume_main_token => |token| {
                if (self.consumeIfEqual(token)) |i| {
                    main_token = i;
                } else {
                    return self.fail(SyntaxErrorKind.UnexpectedToken);
                }
            },
            .consume_token => |token| {
                if (self.consumeIfEqual(token)) |_| {
                    // token consumed: do nothing
                } else {
                    return self.fail(SyntaxErrorKind.UnexpectedToken);
                }
            },
            .parse_node => |parse_node| {
                const node = try parse_node(self);
                try self.addToScratch(node);
            },
            .parse_node_while => |x| {
                while (self.peek() != x.terminator) {
                    const node = try x.parse_node(self);
                    try self.addToScratch(node);
                }
            },
            .add_left => |left| {
                try self.addToScratch(left);
            },
        }
    }

    const references = try self.ast.addNodeReferences(self.scratch.items[scratch_top..]);

    const node = Node{
        .token = main_token,
        .kind = kind,
        .children = references,
    };

    return try self.ast.addNode(node);
}

fn parseRoot(parser: *Parser) SyntaxErrorKind!Node.Index {
    const step = comptime ParseStep{
        .parse_node_while = .{
            .parse_node = &parseStatement,
            .terminator = .eof,
        },
    };

    return parseNode(parser, .root, .{step});
}

fn parseStatement(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try switch (parser.peek()) {
        .print => parsePrint(parser),
        .val => parseAssignment(parser),
        else => parser.fail(SyntaxErrorKind.UnexpectedToken),
    };
}

fn parseAssignment(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try parseNode(parser, .assign, .{
        ParseStep{ .consume_token = .val },
        ParseStep{ .consume_main_token = .identifier },
        ParseStep{ .consume_token = .eq },
        ParseStep{ .parse_node = &parseAdditiveExpression },
        ParseStep{ .consume_token = .semicolon },
    });
}

fn parsePrint(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try parseNode(parser, .print, .{
        ParseStep{ .consume_main_token = .print },
        ParseStep{ .parse_node = &parseAdditiveExpression },
        ParseStep{ .consume_token = .semicolon },
    });
}

fn parseAdditiveExpression(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try parseBinaryExpression(parser, mapAdditiveOperator, parseMultiplicativeExpression);
}

fn parseMultiplicativeExpression(parser: *Parser) SyntaxErrorKind!Node.Index {
    return parseBinaryExpression(parser, mapMultiplicativeOperator, parseNegativeExpression);
}

const ParseOpFn = *const fn (TokenKind) ?NodeKind;

fn mapAdditiveOperator(op: TokenKind) ?NodeKind {
    return switch (op) {
        .plus => .add,
        .minus => .sub,
        else => null,
    };
}

fn mapMultiplicativeOperator(op: TokenKind) ?NodeKind {
    return switch (op) {
        .star => .mul,
        .slash => .div,
        .percent => .mod,
        else => null,
    };
}

fn parseBinaryExpression(parser: *Parser, map_op: ParseOpFn, parse_child: ParseNodeFn) SyntaxErrorKind!Node.Index {
    var left = try parse_child(parser);

    while (true) {
        const op = parser.peek();
        const maybeExpr = map_op(op);
        left = if (maybeExpr) |expr| try createBinaryExpression(parser, left, op, expr, parse_child) else return left;
    }

    unreachable;
}

fn createBinaryExpression(parser: *Parser, left: Node.Index, op: TokenKind, expr_kind: NodeKind, parse_right: ParseNodeFn) SyntaxErrorKind!Node.Index {
    const node = try parseNode(parser, expr_kind, .{
        ParseStep{ .add_left = left },
        ParseStep{ .consume_main_token = op },
        ParseStep{ .parse_node = parse_right },
    });

    return node;
}

fn parseNegativeExpression(parser: *Parser) SyntaxErrorKind!Node.Index {
    return switch (parser.peek()) {
        .minus => parseNode(parser, .negate, .{
            ParseStep{ .consume_main_token = .minus },
            ParseStep{ .parse_node = &parsePrimaryExpression },
        }),
        else => parsePrimaryExpression(parser),
    };
}

fn parsePrimaryExpression(parser: *Parser) SyntaxErrorKind!Node.Index {
    return switch (parser.peek()) {
        .l_paren => parseGroup(parser),
        .identifier => parseNode(parser, .variable, .{ParseStep{ .consume_main_token = .identifier }}),
        .number => parseNode(parser, .int_literal, .{ParseStep{ .consume_main_token = .number }}),
        else => parser.fail(SyntaxErrorKind.UnexpectedToken),
    };
}

fn parseGroup(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try parseNode(parser, .group, .{
        ParseStep{ .consume_main_token = .l_paren },
        ParseStep{ .parse_node = &parseAdditiveExpression },
        ParseStep{ .consume_token = .r_paren },
    });
}
