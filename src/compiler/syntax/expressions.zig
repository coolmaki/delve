const Token = @import("tokens.zig").Token;

pub const ExpressionTag = enum {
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

pub const Expression = union(ExpressionTag) {
    assign: Assign,
    binary: Binary,
    call: Call,
    get: Get,
    grouping: Grouping,
    literal: Literal,
    logical: Logical,
    set: Set,
    unary: Unary,
    variable: Variable,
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
