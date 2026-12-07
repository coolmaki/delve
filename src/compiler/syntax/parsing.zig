const std = @import("std");
const AbstractSyntaxTree = @import("ast.zig").AbstractSyntaxTree;
const Node = @import("ast.zig").Node;
const Expression = @import("expressions.zig").Expression;
const Statement = @import("statements.zig").Statement;
const tokens = @import("tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.Kind;

pub fn parse(ast: *AbstractSyntaxTree) !void {
    var parser = Parser.init(ast);
    defer parser.deinit();

    // todo: ...parse?

    while (!parser.isEof()) {}
}

const Parser = struct {
    ast: *AbstractSyntaxTree,
    tokenIndex: u32,
    scratch: std.ArrayList(u32),

    pub fn init(ast: *AbstractSyntaxTree) Parser {
        return Parser{
            .ast = ast,
            .tokenIndex = 0,
            .scratch = .empty,
        };
    }

    pub fn deinit(self: *Parser) void {
        self.scratch.deinit(self.ast.gpa);
    }

    pub fn peek(self: *const Parser) TokenKind {
        return self.ast.tokens.items(.kind)[self.tokenIndex];
    }

    pub fn isEof(self: *const Parser) bool {
        return switch (self.peek()) {
            .special => |special| switch (special) {
                .eof => true,
                else => false,
            },
            else => false,
        };
    }

    pub fn consume(self: *const Parser) u32 {
        const i = self.tokenIndex;

        if (!self.isEof()) {
            self.tokenIndex += 1;
        }

        return i;
    }

    pub fn consumeIfEqual(self: *const Parser, kind: TokenKind) u32 {
        return if (self.peek() == kind) self.consume() else -1;
    }
};
