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
    token_index: u32,
    scratch: std.ArrayList(u32),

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

    pub fn peek(self: *const Parser) TokenKind {
        return self.ast.tokens.items(.kind)[self.token_index];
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
        const i = self.token_index;

        if (!self.isEof()) {
            self.token_index += 1;
        }

        return i;
    }

    pub fn consumeIfEqual(self: *const Parser, kind: TokenKind) u32 {
        return if (self.peek() == kind) self.consume() else -1;
    }
};
