const std = @import("std");

pub const Token = struct {
    kind: TokenKind,
    start: Index,
    end: Index,
    line: u32,
    column: u32,

    pub const Index = u32;

    pub fn parseKeyword(str: []const u8) ?TokenKind {
        return kw_lookup.get(str);
    }

    pub fn debug(self: Token, source: []const u8) void {
        const value = source[self.start..self.end];

        switch (self.kind) {
            .identifier => std.debug.print("(ln{d}, col{d}) {s} <{s}>\n", .{ self.line, self.column, value, @tagName(self.kind) }),
            else => std.debug.print("(ln{d}, col{d}) {s} <{s}:{s}>\n", .{ self.line, self.column, value, @tagName(self.kind.category()), @tagName(self.kind) }),
        }
    }
};

pub const TokenKind = enum {
    identifier,

    // keyword
    print,
    val,
    @"or",
    @"and",
    not,
    true,
    false,

    // operator - numeric
    plus,
    minus,
    star,
    slash,
    percent,

    // operator - logic
    eq_eq,
    bang_eq,
    lt,
    lte,
    gt,
    gte,

    // operator - assignment
    eq,
    // operator - other
    dot,

    // delimiter
    l_paren,
    r_paren,
    semicolon,

    // literal
    int,
    hex_int,
    bin_int,
    float,
    string,

    // special
    space,
    indent,
    newline,
    eof,
    invalid,

    pub const Category = enum {
        keyword,
        operator,
        delimiter,
        literal,
        identifier,
        special,
    };

    pub const OperatorCategory = enum {
        arithmetic,
        assignment,
        other,
        invalid,
    };

    pub fn category(self: TokenKind) Category {
        return switch (self) {
            .identifier => .identifier,

            // keyword
            .print => .keyword,
            .val => .keyword,
            .@"and" => .keyword,
            .@"or" => .keyword,
            .not => .keyword,
            .true => .keyword,
            .false => .keyword,

            // operator - numeric
            .plus => .operator,
            .minus => .operator,
            .star => .operator,
            .slash => .operator,
            .percent => .operator,

            // operator - logic
            .eq_eq => .operator,
            .bang_eq => .operator,
            .lt => .operator,
            .lte => .operator,
            .gt => .operator,
            .gte => .operator,

            // operator - assignment
            .eq => .operator,
            // operator - other
            .dot => .operator,

            // delimiter
            .l_paren => .delimiter,
            .r_paren => .delimiter,
            .semicolon => .delimiter,

            // literal
            .int => .literal,
            .hex_int => .literal,
            .bin_int => .literal,
            .float => .literal,
            .string => .literal,

            //special
            .space => .special,
            .indent => .special,
            .newline => .special,
            .eof => .special,
            .invalid => .special,
        };
    }
};

const kw_lookup = std.StaticStringMap(TokenKind).initComptime(.{
    .{ "and", TokenKind.@"and" },
    .{ "false", TokenKind.false },
    .{ "not", TokenKind.not },
    .{ "or", TokenKind.@"or" },
    .{ "print", TokenKind.print },
    .{ "true", TokenKind.true },
    .{ "val", TokenKind.val },
});
