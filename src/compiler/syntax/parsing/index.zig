const std = @import("std");

const errors = @import("../errors.zig");
const SyntaxErrorKind = errors.SyntaxErrorKind;
const SyntaxError = errors.SyntaxError;

const tokens = @import("../tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.Kind;

const AbstractSyntaxTree = @import("../ast.zig").AbstractSyntaxTree;
const Node = @import("../ast.zig").Node;
const NodeKind = @import("../ast.zig").NodeKind;
const NodeRange = @import("../ast.zig").NodeRange;

const Parser = @import("parser.zig").Parser;
const helpers = @import("helpers.zig");
const ParseStep = helpers.ParseStep;
const numeric = @import("numeric.zig");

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

    ast.root = try numeric.parseAdditiveExpression(&parser);

    if (debug) {
        parser.printNode(ast.root, 0);
    }
}

fn parseRoot(parser: *Parser) SyntaxErrorKind!Node.Index {
    const step = comptime helpers.ParseStep{
        .parse_node_while = .{
            .parse_node = &parseStatement,
            .terminator = .eof,
        },
    };

    return helpers.parseNode(parser, .root, .{step});
}

fn parseStatement(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try switch (parser.peek()) {
        .print => parsePrint(parser),
        .val => parseAssignment(parser),
        else => parser.fail(SyntaxErrorKind.UnexpectedToken),
    };
}

fn parseAssignment(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try helpers.parseNode(parser, .assign, .{
        ParseStep{ .consume_token = .val },
        ParseStep{ .consume_main_token = .identifier },
        ParseStep{ .consume_token = .eq },
        ParseStep{ .parse_node = &numeric.parseAdditiveExpression },
        ParseStep{ .consume_token = .semicolon },
    });
}

fn parsePrint(parser: *Parser) SyntaxErrorKind!Node.Index {
    return try helpers.parseNode(parser, .print, .{
        ParseStep{ .consume_main_token = .print },
        ParseStep{ .parse_node = &numeric.parseAdditiveExpression },
        ParseStep{ .consume_token = .semicolon },
    });
}
