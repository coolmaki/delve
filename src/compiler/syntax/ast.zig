const std = @import("std");
const Allocator = std.mem.Allocator;
const Token = @import("tokens.zig").Token;

pub const AbstractSyntaxTree = struct {
    gpa: Allocator,
    source: []const u8,
    tokens: std.MultiArrayList(Token),
    nodes: std.MultiArrayList(Node),
    extra: std.ArrayList(u32),

    pub fn initCopy(gpa: Allocator, source: []const u8) !AbstractSyntaxTree {
        return AbstractSyntaxTree{
            .gpa = gpa,
            .source = try gpa.dupe(u8, source),
            .tokens = .empty,
            .nodes = .empty,
            .extra = .empty,
        };
    }

    pub fn initOwned(gpa: Allocator, source: []const u8) AbstractSyntaxTree {
        return AbstractSyntaxTree{
            .gpa = gpa,
            .source = source,
            .tokens = .empty,
            .nodes = .empty,
            .extra = .empty,
        };
    }

    pub fn deinit(self: *AbstractSyntaxTree) void {
        self.gpa.free(self.source);
        self.tokens.deinit(self.gpa);
        self.nodes.deinit(self.gpa);
        self.extra.deinit(self.gpa);
        self.* = undefined;
    }
};

const Node = struct {
    token: u32,
    kind: NodeKind,
    children: ExtraRange,
};

const NodeKindTag = enum {
    expression,
    statement,
};

const NodeKind = union(NodeKindTag) {
    expression: Expression,
    statement: Statement,
};

const Expression = enum {
    assign,
    binary,
    call,
    get,
    grouping,
    literal,
    logical,
    set,
    unary,
    variable,
};

const Statement = enum {
    block,
    expression,
    function,
    @"if",
    print,
    @"return",
    @"var",
    @"while",
};

const ExtraRange = struct {
    start: u32,
    len: u32,
};
