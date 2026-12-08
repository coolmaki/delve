const Token = @import("tokens.zig").Token;
const expressions = @import("expressions.zig");

pub const StatementTag = enum {
    block,
    expression,
    function,
    @"if",
    print,
    @"return",
    @"var",
    @"while",
};

pub const Statement = union(StatementTag) {
    block: Block,
    expression: Expression,
    function: Function,
    @"if": If,
    print: Print,
    @"return": Return,
    @"var": Var,
    @"while": While,
};

pub const Block = struct {
    statements: []const *const Statement,
};

pub const Expression = struct {
    expression: *const expressions.Expression,
};

pub const Function = struct {
    name: Token,
    params: []const *const Token,
    body: []const *const Statement,
};

pub const If = struct {
    condition: *const Expression,
    then_branch: *const Statement,
    else_branch: *const Statement,
};

pub const Print = struct {
    expression: *const Expression,
};

pub const Return = struct {
    keyword: Token,
    value: *const Expression,
};

pub const Var = struct {
    name: Token,
    initializer: *const Expression,
};

pub const While = struct {
    condition: *const Expression,
    body: *const Statement,
};
