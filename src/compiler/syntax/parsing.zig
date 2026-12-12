const std = @import("std");
const AbstractSyntaxTree = @import("ast.zig").AbstractSyntaxTree;
const Node = @import("ast.zig").Node;
const tokens = @import("tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.Kind;

pub fn parse(ast: *AbstractSyntaxTree) !void {
    var parser = Parser.init(ast);
    defer parser.deinit();
    try parser.parseProgram();
}

const Parser = struct {
    ast: *AbstractSyntaxTree,
    token_index: u32,
    scratch: std.ArrayList(Node.Index),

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

    pub fn initScratch(self: *Parser) usize {
        return self.scratch.items.len;
    }

    pub fn deinitScratch(self: *Parser, top: usize) void {
        self.scratch.shrinkRetainingCapacity(top);
    }

    pub fn addToScratch(self: *Parser, node: Node.Index) !void {
        try self.scratch.append(self.ast.gpa, node);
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

    pub fn consume(self: *const Parser) Token.Index {
        const i = self.token_index;

        if (!self.isEof()) {
            self.token_index += 1;
        }

        return i;
    }

    pub fn consumeIfEqual(self: *const Parser, kind: TokenKind) ?Node.Index {
        return if (self.peek() == kind) self.consume() else null;
    }

    fn parseProgram(self: *Parser) !void {
        const root = try self.ast.addNode(.{
            .token = 0,
            .kind = .program,
            .children = .{ .start = 0, .len = 0 },
        });

        const scratch_top = self.initScratch();
        defer self.deinitScratch(scratch_top);

        while (!self.isEof()) {
            const statement = try self.parseStatement();
            try self.addToScratch(statement);
        }

        const root_children = try self.ast.addNodeReferences(self.scratch.items[scratch_top..]);

        self.ast.nodes.items(.children)[@intCast(root)] = root_children;
    }

    fn parseStatement(self: *Parser) !Node.Index {
        const token = self.peek();

        return try switch (token) {
            .keyword => |kw| switch (kw) {
                .print => self.parsePrint(),
                .val => self.parsePrint(),
                else => ParserError.UnexpectedToken,
            },
            else => ParserError.UnexpectedToken,
        };
    }

    fn parseAssignment(self: *Parser) !Node.Index {
        return ParserError.NotImplemented;
    }

    fn parsePrint(self: *Parser) !Node.Index {
        return ParserError.NotImplemented;
    }
};

pub const ParserError = error{
    NotImplemented,
    OutOfMemory,
    UnexpectedToken,
};
