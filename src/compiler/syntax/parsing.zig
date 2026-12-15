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

    ast.root = parser.parseRoot() catch {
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

    ast.root = try parser.parseExpression();

    if (debug) {
        parser.printNode(ast.root, 0);
    }
}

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

    fn expect(self: *Parser, kind: TokenKind) !void {
        if (self.peek() != kind) {
            return self.fail(SyntaxErrorKind.UnexpectedToken);
        }
    }

    fn fail(self: *Parser, kind: SyntaxErrorKind) SyntaxErrorKind {
        const e = SyntaxError{ .kind = kind, .token = self.consume() };
        self.ast.errors.append(self.ast.gpa, e) catch unreachable;
        return kind;
    }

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

    fn parseRoot(self: *Parser) SyntaxErrorKind!Node.Index {
        const step = comptime ParseStep{
            .parse_node_while = .{
                .parse_node = &parseStatement,
                .terminator = .eof,
            },
        };

        return self.parseNode(.root, .{step});
    }

    fn parseStatement(self: *Parser) SyntaxErrorKind!Node.Index {
        return try switch (self.peek()) {
            .print => self.parsePrint(),
            .val => self.parseAssignment(),
            else => self.fail(SyntaxErrorKind.UnexpectedToken),
        };
    }

    fn parseAssignment(self: *Parser) SyntaxErrorKind!Node.Index {
        return try self.parseNode(.assign, .{
            ParseStep{ .consume_token = .val },
            ParseStep{ .consume_main_token = .identifier },
            ParseStep{ .consume_token = .eq },
            ParseStep{ .parse_node = &parseExpression },
            ParseStep{ .consume_token = .semicolon },
        });
    }

    fn parsePrint(self: *Parser) SyntaxErrorKind!Node.Index {
        return try self.parseNode(.print, .{
            ParseStep{ .consume_main_token = .print },
            ParseStep{ .parse_node = &parseExpression },
            ParseStep{ .consume_token = .semicolon },
        });
    }

    fn parseExpression(self: *Parser) SyntaxErrorKind!Node.Index {
        const left = try self.parseTerm();
        return self.parseExpressionRecursive(left);
    }

    fn parseExpressionRecursive(self: *Parser, left: Node.Index) SyntaxErrorKind!Node.Index {
        return switch (self.peek()) {
            .plus => self.parseExpressionWithOp(left, .plus, .add),
            .minus => self.parseExpressionWithOp(left, .minus, .sub),
            else => left,
        };
    }

    fn parseExpressionWithOp(self: *Parser, left: Node.Index, op: TokenKind, kind: NodeKind) SyntaxErrorKind!Node.Index {
        const node = try self.parseNode(kind, .{
            ParseStep{ .add_left = left },
            ParseStep{ .consume_main_token = op },
            ParseStep{ .parse_node = &parseTerm },
        });

        return self.parseExpressionRecursive(node);
    }

    fn parseTerm(self: *Parser) SyntaxErrorKind!Node.Index {
        const left = try self.parseUnary();
        return self.parseTermRecursive(left);
    }

    fn parseTermRecursive(self: *Parser, left: Node.Index) SyntaxErrorKind!Node.Index {
        return switch (self.peek()) {
            .star => self.parseTermWithOp(left, .star, .mul),
            .slash => self.parseTermWithOp(left, .slash, .div),
            .percent => self.parseTermWithOp(left, .percent, .mod),
            else => left,
        };
    }

    fn parseTermWithOp(self: *Parser, left: Node.Index, op: TokenKind, kind: NodeKind) SyntaxErrorKind!Node.Index {
        const node = try self.parseNode(kind, .{
            ParseStep{ .add_left = left },
            ParseStep{ .consume_main_token = op },
            ParseStep{ .parse_node = &parseUnary },
        });

        return self.parseTermRecursive(node);
    }

    fn parseGroup(self: *Parser) SyntaxErrorKind!Node.Index {
        return try self.parseNode(.group, .{
            ParseStep{ .consume_main_token = .l_paren },
            ParseStep{ .parse_node = &parseExpression },
            ParseStep{ .consume_token = .r_paren },
        });
    }

    fn parseUnary(self: *Parser) SyntaxErrorKind!Node.Index {
        return switch (self.peek()) {
            .minus => self.parseNode(.negate, .{
                ParseStep{ .consume_main_token = .minus },
                ParseStep{ .parse_node = &parsePrimary },
            }),
            else => self.parsePrimary(),
        };
    }

    fn parsePrimary(self: *Parser) SyntaxErrorKind!Node.Index {
        return switch (self.peek()) {
            .l_paren => self.parseGroup(),
            .identifier => self.parseNode(.variable, .{ParseStep{ .consume_main_token = .identifier }}),
            .number => self.parseNode(.int_literal, .{ParseStep{ .consume_main_token = .number }}),
            else => self.fail(SyntaxErrorKind.UnexpectedToken),
        };
    }
};
