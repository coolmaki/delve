const errors = @import("../errors.zig");
const SyntaxErrorKind = errors.SyntaxErrorKind;

const tokens = @import("../tokens.zig");
const TokenKind = tokens.Kind;

const ast = @import("../ast.zig");
const Node = ast.Node;
const NodeKind = ast.NodeKind;

const Parser = @import("parser.zig").Parser;

const helpers = @import("helpers.zig");
const ParseStep = helpers.ParseStep;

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

pub fn parseAdditiveExpression(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try helpers.parseBinaryExpression(parser, mapAdditiveOperator, parseMultiplicativeExpression);
}

pub fn parseMultiplicativeExpression(parser: *Parser) SyntaxErrorKind!Node.Index {
    return helpers.parseBinaryExpression(parser, mapMultiplicativeOperator, parseNegativeExpression);
}

pub fn parseNegativeExpression(parser: *Parser) SyntaxErrorKind!Node.Index {
    return switch (parser.peek()) {
        .minus => helpers.parseNode(parser, .negate, .{
            ParseStep{ .consume_main_token = .minus },
            ParseStep{ .parse_node = &helpers.parsePrimaryExpression },
        }),
        else => helpers.parsePrimaryExpression(parser),
    };
}
