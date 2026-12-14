const std = @import("std");
const Allocator = std.mem.Allocator;
const Token = @import("tokens.zig").Token;
const SyntaxError = @import("errors.zig").SyntaxError;

pub const AbstractSyntaxTree = struct {
    gpa: Allocator,
    source: []const u8,
    tokens: std.MultiArrayList(Token),
    nodes: std.MultiArrayList(Node),
    extra: std.ArrayList(Node.Index),
    errors: std.ArrayList(SyntaxError),

    pub fn initCopy(gpa: Allocator, source: []const u8) !AbstractSyntaxTree {
        return AbstractSyntaxTree{
            .gpa = gpa,
            .source = try gpa.dupe(u8, source),
            .tokens = .empty,
            .nodes = .empty,
            .extra = .empty,
            .errors = .empty,
        };
    }

    pub fn initOwned(gpa: Allocator, source: []const u8) AbstractSyntaxTree {
        return AbstractSyntaxTree{
            .gpa = gpa,
            .source = source,
            .tokens = .empty,
            .nodes = .empty,
            .extra = .empty,
            .errors = .empty,
        };
    }

    pub fn deinit(self: *AbstractSyntaxTree) void {
        self.gpa.free(self.source);
        self.tokens.deinit(self.gpa);
        self.nodes.deinit(self.gpa);
        self.extra.deinit(self.gpa);
        self.errors.deinit(self.gpa);
        self.* = undefined;
    }

    pub fn addNode(self: *AbstractSyntaxTree, node: Node) !Node.Index {
        const i = self.nodes.len;
        try self.nodes.append(self.gpa, node);

        // TODO: remove once parsing works
        const token = self.tokens.get(node.token);
        const token_str = self.source[token.start..token.end];
        // end of todo

        std.debug.print("{s}:{s}\n", .{ @tagName(node.kind), token_str });
        return @intCast(i);
    }

    pub fn addNodeReferences(self: *AbstractSyntaxTree, references: []const Node.Index) !ExtraRange {
        const start = self.extra.items.len;
        try self.extra.appendSlice(self.gpa, references);
        return .{ .start = @intCast(start), .len = @intCast(references.len) };
    }
};

pub const Node = struct {
    token: Token.Index,
    kind: NodeKind,
    children: ExtraRange,

    pub const Index = u32;
};

pub const NodeKind = enum {
    //program
    root,

    // statement
    assign,
    print,

    // expression
    add,
    sub,
    mul,
    div,
    mod,
    group,
    negate,
    int_literal,
    variable,

    pub const Category = enum {
        program,
        statement,
        expression,
    };

    pub fn category(self: NodeKind) Category {
        return switch (self) {
            .root => .program,

            // statement
            .assign => .statement,
            .print => .statement,

            // expression
            .add => .expression,
            .sub => .expression,
            .mul => .expression,
            .div => .expression,
            .mod => .expression,
            .group => .expression,
            .negate => .expression,
            .int_literal => .expression,
            .variable => .expression,
        };
    }
};

pub const ExtraRange = struct {
    start: u32,
    len: u32,
};
