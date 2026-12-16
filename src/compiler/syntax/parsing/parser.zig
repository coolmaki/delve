const std = @import("std");

const errors = @import("../errors.zig");
const SyntaxError = errors.SyntaxError;
const SyntaxErrorKind = errors.SyntaxErrorKind;

const tokens = @import("../tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.Kind;

const ast = @import("../ast.zig");
const AbstractSyntaxTree = ast.AbstractSyntaxTree;
const Node = ast.Node;

pub const Parser = struct {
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

    pub fn init(data: *AbstractSyntaxTree) Parser {
        return Parser{
            .ast = data,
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
