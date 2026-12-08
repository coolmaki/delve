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

pub const Assign = struct {
    name: Token,
    value: *const Expression,
};

pub const Binary = struct {
    operator: Token,
    left: *const Expression,
    right: *const Expression,
};

pub const Call = struct {
    callee: *const Expression,
    paren: Token,
    arguments: []const *const Expression,
};

pub const Get = struct {
    object: *const Expression,
    name: Token,
};

pub const Grouping = struct {
    expression: *const Expression,
};

pub const Literal = struct {
    value: Token,
};

pub const Logical = struct {
    operator: Token,
    left: *const Expression,
    right: *const Expression,
};

pub const Set = struct {
    object: *const Expression,
    name: Token,
    value: *const Expression,
};

pub const Unary = struct {
    operator: Token,
    right: *const Expression,
};

pub const Variable = struct {
    name: Token,
};
