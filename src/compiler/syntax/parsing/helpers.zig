const errors = @import("../errors.zig");
const SyntaxErrorKind = errors.SyntaxErrorKind;

const tokens = @import("../tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.Kind;

const ast = @import("../ast.zig");
const Node = ast.Node;
const NodeKind = ast.NodeKind;

const Parser = @import("parser.zig").Parser;
const numeric = @import("numeric.zig");

const ParseNodeFn = *const fn (*Parser) SyntaxErrorKind!Node.Index;

const ParseStepKind = enum {
    parse_node,
    parse_node_while,
    consume_main_token,
    consume_token,
    add_left,
};

pub const ParseStep = union(ParseStepKind) {
    parse_node: ParseNodeFn,
    parse_node_while: struct { parse_node: ParseNodeFn, terminator: TokenKind },
    consume_main_token: TokenKind,
    consume_token: TokenKind,
    add_left: Token.Index,
};

pub fn parseNode(self: *Parser, kind: NodeKind, steps: anytype) !Node.Index {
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

pub const ParseOpFn = *const fn (TokenKind) ?NodeKind;

pub fn parseBinaryExpression(parser: *Parser, map_op: ParseOpFn, parse_child: ParseNodeFn) SyntaxErrorKind!Node.Index {
    var left = try parse_child(parser);

    while (true) {
        const op = parser.peek();
        const maybeExpr = map_op(op);
        left = if (maybeExpr) |expr| try createBinaryExpressionNode(parser, left, op, expr, parse_child) else return left;
    }

    unreachable;
}

fn createBinaryExpressionNode(parser: *Parser, left: Node.Index, op: TokenKind, expr_kind: NodeKind, parse_right: ParseNodeFn) SyntaxErrorKind!Node.Index {
    return try parseNode(parser, expr_kind, .{
        ParseStep{ .add_left = left },
        ParseStep{ .consume_main_token = op },
        ParseStep{ .parse_node = parse_right },
    });
}

pub fn parsePrimaryExpression(parser: *Parser) SyntaxErrorKind!Node.Index {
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
        ParseStep{ .parse_node = &numeric.parseAdditiveExpression },
        ParseStep{ .consume_token = .r_paren },
    });
}
