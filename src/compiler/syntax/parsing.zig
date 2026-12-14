const std = @import("std");
const AbstractSyntaxTree = @import("ast.zig").AbstractSyntaxTree;
const errors = @import("errors.zig");
const SyntaxErrorKind = errors.SyntaxErrorKind;
const SyntaxError = errors.SyntaxError;
const Node = @import("ast.zig").Node;
const NodeKind = @import("ast.zig").NodeKind;
const ExtraRange = @import("ast.zig").ExtraRange;
const tokens = @import("tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.Kind;

pub fn parse(ast: *AbstractSyntaxTree, comptime debug: bool) !void {
    var parser = Parser.init(ast);
    defer parser.deinit();
    parser.parseRoot() catch {
        for (ast.errors.items) |e| {
            const token = ast.tokens.get(e.token);
            const token_str = ast.source[token.start..token.end];
            std.debug.print("{}: \"{s}\"\n", .{ e.kind, token_str });
        }
    };

    if (debug) {
        parser.printNode(0);
    }
}

const ParseNodeFn = *const fn (*Parser) SyntaxErrorKind!Node.Index;

const ParseStepKind = enum {
    parse_node,
    consume_main_token,
    consume_token,
    add_left,
};

const ParseStep = union(ParseStepKind) {
    parse_node: ParseNodeFn,
    consume_main_token: TokenKind,
    consume_token: TokenKind,
    add_left: Token.Index,
};

const Parser = struct {
    ast: *AbstractSyntaxTree,
    token_index: u32,
    scratch: std.ArrayList(Node.Index),

    fn printNode(self: *Parser, node_index: Node.Index) void {
        const node = self.ast.nodes.get(node_index);
        const token = self.ast.tokens.get(node.token);
        const token_str = self.ast.source[token.start..token.end];
        std.debug.print("{s}:({s})\n", .{ @tagName(node.kind), token_str });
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

    pub fn addToScratch(self: *Parser, node: Node.Index) SyntaxErrorKind!void {
        self.scratch.append(self.ast.gpa, node) catch return self.fail(SyntaxErrorKind.OutOfMemory);
    }

    pub fn peek(self: *const Parser) TokenKind {
        return self.ast.tokens.items(.kind)[self.token_index];
    }

    pub fn isEof(self: *const Parser) bool {
        return self.peek() == .eof;
    }

    pub fn consume(self: *Parser) Token.Index {
        const i = self.token_index;

        if (!self.isEof()) {
            self.token_index += 1;
        }

        return i;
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
                .add_left => |left| {
                    try self.addToScratch(left);
                },
            }
        }

        const children = try self.ast.addNodeReferences(self.scratch.items[scratch_top..]);

        return ChildrenResult{
            .token = main_token,
            .range = children,
        };
    }

    fn parseRoot(self: *Parser) SyntaxErrorKind!void {
        const root = try self.ast.addNode(.{
            .token = 0,
            .kind = .root,
            .children = .{ .start = 0, .len = 0 },
        });

        const scratch_top = self.scratch.items.len;
        defer self.scratch.shrinkRetainingCapacity(scratch_top);

        while (!self.isEof()) {
            const statement = try self.parseStatement();
            try self.addToScratch(statement);
        }

        const root_children = try self.ast.addNodeReferences(self.scratch.items[scratch_top..]);

        self.ast.nodes.items(.children)[@intCast(root)] = root_children;
    }

    fn parseStatement(self: *Parser) SyntaxErrorKind!Node.Index {
        return try switch (self.peek()) {
            .print => self.parsePrint(),
            .val => self.parseAssignment(),
            else => self.fail(SyntaxErrorKind.UnexpectedToken),
        };
    }

    fn parseAssignment(self: *Parser) SyntaxErrorKind!Node.Index {
        const result = try self.parseChildren(.{
            ParseStep{ .consume_token = .val },
            ParseStep{ .consume_main_token = .identifier },
            ParseStep{ .consume_token = .eq },
            ParseStep{ .parse_node = &parseExpression },
            ParseStep{ .consume_token = .semicolon },
        });

        const node = Node{
            .token = result.token,
            .kind = .assign,
            .children = result.range,
        };

        return self.ast.addNode(node);
    }

    fn parsePrint(self: *Parser) SyntaxErrorKind!Node.Index {
        const result = try self.parseChildren(.{
            ParseStep{ .consume_main_token = .print },
            ParseStep{ .parse_node = &parseExpression },
            ParseStep{ .consume_token = .semicolon },
        });

        const node = Node{
            .token = result.token,
            .kind = .print,
            .children = result.range,
        };

        return self.ast.addNode(node);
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
        const result = try self.parseChildren(.{
            ParseStep{ .add_left = left },
            ParseStep{ .consume_main_token = op },
            ParseStep{ .parse_node = &parseTerm },
        });

        const node = Node{
            .token = result.token,
            .kind = kind,
            .children = result.range,
        };

        const inner_left = try self.ast.addNode(node);

        return self.parseExpressionRecursive(inner_left);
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
        const result = try self.parseChildren(.{
            ParseStep{ .add_left = left },
            ParseStep{ .consume_main_token = op },
            ParseStep{ .parse_node = &parseUnary },
        });

        const node = Node{
            .token = result.token,
            .kind = kind,
            .children = result.range,
        };

        const inner_left = try self.ast.addNode(node);

        return self.parseTermRecursive(inner_left);
    }

    fn parseGroup(self: *Parser) SyntaxErrorKind!Node.Index {
        const result = try self.parseChildren(.{
            ParseStep{ .consume_main_token = .l_paren },
            ParseStep{ .parse_node = &parseExpression },
            ParseStep{ .consume_token = .r_paren },
        });

        const node = Node{
            .token = result.token,
            .kind = .group,
            .children = result.range,
        };

        return self.ast.addNode(node);
    }

    fn parseUnary(self: *Parser) SyntaxErrorKind!Node.Index {
        const next = self.peek();

        if (next != TokenKind.minus) {
            return self.parsePrimary();
        }

        const result = try self.parseChildren(.{
            ParseStep{ .consume_main_token = .minus },
            ParseStep{ .parse_node = &parsePrimary },
        });

        const node = Node{
            .token = result.token,
            .kind = .negate,
            .children = result.range,
        };

        return self.ast.addNode(node);
    }

    fn parsePrimary(self: *Parser) SyntaxErrorKind!Node.Index {
        return switch (self.peek()) {
            .l_paren => self.parseGroup(),
            .identifier => {
                const token = self.consume();
                const node = Node{
                    .token = token,
                    .kind = .variable,
                    .children = .{ .start = 0, .len = 0 },
                };

                return self.ast.addNode(node);
            },
            .number => {
                const token = self.consume();
                const node = Node{
                    .token = token,
                    .kind = .int_literal,
                    .children = .{ .start = 0, .len = 0 },
                };

                return self.ast.addNode(node);
            },
            else => self.fail(SyntaxErrorKind.UnexpectedToken),
        };
    }
};
