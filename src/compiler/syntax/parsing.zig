const std = @import("std");
const AbstractSyntaxTree = @import("ast.zig").AbstractSyntaxTree;
const errors = @import("errors.zig");
const SyntaxErrorKind = errors.SyntaxErrorKind;
const SyntaxError = errors.SyntaxError;
const Node = @import("ast.zig").Node;
const ExtraRange = @import("ast.zig").ExtraRange;
const tokens = @import("tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.Kind;

pub fn parse(ast: *AbstractSyntaxTree, comptime debug: bool) !void {
    var parser = Parser.init(ast);
    defer parser.deinit();
    try parser.parseProgram();

    if (debug) {
        parser.printNode(0);
    }
}

const ParseNodeFn = *const fn (*Parser) SyntaxErrorKind!Node.Index;

const ParseStepKind = enum {
    parse_node,
    consume_main_token,
    consume_token,
};

const ParseStep = union(ParseStepKind) {
    parse_node: ParseNodeFn,
    consume_main_token: TokenKind,
    consume_token: TokenKind,
};

const Parser = struct {
    ast: *AbstractSyntaxTree,
    token_index: u32,
    scratch: std.ArrayList(Node.Index),

    fn printNode(self: *Parser, node_index: Node.Index) void {
        const node = self.ast.nodes.get(node_index);
        const token = self.ast.tokens.get(node.token);
        const token_str = self.ast.source[token.start..token.end];
        std.debug.print("{s}:({s})", .{ @tagName(node.kind), token_str });
        if (node.children.len > 0) {
            const children_start = node.children.start;
            const children_end = children_start + node.children.len;
            const children = self.ast.extra.items[children_start..children_end];
            for (children) |i| {
                self.printNode(i);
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

    pub fn consume(self: *Parser) Token.Index {
        const i = self.token_index;

        if (!self.isEof()) {
            self.token_index += 1;
        }

        return i;
    }

    pub fn consumeIfEqual(self: *Parser, kind: TokenKind) ?Token.Index {
        return if (self.peek().equals(kind)) self.consume() else null;
    }

    fn fail(self: *Parser, kind: SyntaxErrorKind) SyntaxErrorKind {
        const e = SyntaxError{ .kind = kind, .token = self.consume() };
        self.ast.errors.append(self.ast.gpa, e) catch unreachable;
        return kind;
    }

    const ChildrenResult = struct {
        token: Token.Index,
        range: ExtraRange,
    };

    fn parseChildren(self: *Parser, parsers: anytype) !ChildrenResult {
        const scratch_top = self.scratch.items.len;
        defer self.scratch.shrinkRetainingCapacity(scratch_top);

        var main_token: Token.Index = 0;

        inline for (parsers) |parse_step| {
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
            }
        }

        const children = try self.ast.addNodeReferences(self.scratch.items[scratch_top..]);

        return ChildrenResult{
            .token = main_token,
            .range = children,
        };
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
                .val => self.parseAssignment(),
            },
            else => self.fail(SyntaxErrorKind.UnexpectedToken),
        };
    }

    fn parseAssignment(self: *Parser) !Node.Index {
        _ = self.consume();
        const result = try self.parseChildren(.{
            ParseStep{ .consume_main_token = .identifier },
            ParseStep{ .consume_token = TokenKind{ .operator = .eq } },
            ParseStep{ .parse_node = &parseExpression },
        });

        const node = Node{
            .token = result.token,
            .kind = .{ .statement = .val },
            .children = result.range,
        };

        return self.ast.addNode(node);
    }

    fn parsePrint(self: *Parser) !Node.Index {
        const result = try self.parseChildren(.{
            ParseStep{ .consume_main_token = .{ .keyword = .print } },
            ParseStep{ .parse_node = &parseExpression },
        });

        const node = Node{
            .token = result.token,
            .kind = .{ .statement = .val },
            .children = result.range,
        };

        return self.ast.addNode(node);
    }

    fn parseExpression(self: *Parser) !Node.Index {
        return self.fail(SyntaxErrorKind.NotImplemented);
    }
};
