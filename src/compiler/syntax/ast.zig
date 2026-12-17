const std = @import("std");
const Allocator = std.mem.Allocator;
const Token = @import("tokens.zig").Token;
const SyntaxErrorDetails = @import("errors.zig").SyntaxErrorDetails;

pub const AbstractSyntaxTree = struct {
    gpa: Allocator,
    source: []const u8,
    tokens: std.MultiArrayList(Token),
    root: Node.Index,
    nodes: std.MultiArrayList(Node),
    node_references: std.ArrayList(Node.Index),
    errors: std.ArrayList(SyntaxErrorDetails),

    pub fn initCopy(gpa: Allocator, source: []const u8) !AbstractSyntaxTree {
        return AbstractSyntaxTree{
            .gpa = gpa,
            .source = try gpa.dupe(u8, source),
            .tokens = .empty,
            .root = 0,
            .nodes = .empty,
            .node_references = .empty,
            .errors = .empty,
        };
    }

    pub fn initOwned(gpa: Allocator, source: []const u8) AbstractSyntaxTree {
        return AbstractSyntaxTree{
            .gpa = gpa,
            .source = source,
            .tokens = .empty,
            .root = 0,
            .nodes = .empty,
            .node_references = .empty,
            .errors = .empty,
        };
    }

    pub fn deinit(self: *AbstractSyntaxTree) void {
        self.gpa.free(self.source);
        self.tokens.deinit(self.gpa);
        self.nodes.deinit(self.gpa);
        self.node_references.deinit(self.gpa);
        self.errors.deinit(self.gpa);
        self.* = undefined;
    }

    pub fn addNode(self: *AbstractSyntaxTree, node: Node) !Node.Index {
        const i = self.nodes.len;
        try self.nodes.append(self.gpa, node);
        return @intCast(i);
    }

    pub fn addNodeReferences(self: *AbstractSyntaxTree, references: []const Node.Index) !NodeRange {
        const start = self.node_references.items.len;
        try self.node_references.appendSlice(self.gpa, references);
        return .{ .start = @intCast(start), .len = @intCast(references.len) };
    }

    pub fn printErrors(self: AbstractSyntaxTree) void {
        for (self.errors.items) |e| {
            const token = self.tokens.get(e.token);
            const token_src = self.source[token.start..token.end];
            std.debug.print("{} (ln{d},col{d}): {s}\n", .{ e.kind, token.line, token.column, token_src });
        }
    }
};

pub const Node = struct {
    token: Token.Index,
    kind: NodeKind,
    children: NodeRange,

    pub const Index = u32;
};

pub const NodeKind = enum {
    program,

    // statement
    assign,
    print,

    // expression - numeric
    add,
    sub,
    mul,
    div,
    mod,

    // expression - logic
    @"or",
    @"and",
    not,
    eql,
    neq,
    lt,
    lte,
    gt,
    gte,

    // expression
    group,
    negate,
    int_literal,
    float_literal,
    bool_literal,
    variable,

    pub const Category = enum {
        program,
        statement,
        expression,
    };

    pub fn category(self: NodeKind) Category {
        return switch (self) {
            .program => .program,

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
            .float_literal => .expression,
            .variable => .expression,
        };
    }
};

pub const NodeRange = struct {
    start: u32,
    len: u32,
};
