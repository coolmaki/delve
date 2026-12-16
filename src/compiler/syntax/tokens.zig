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

    // operator - arithmetic
    plus,
    minus,
    star,
    slash,
    percent,

    // operator - assignment
    eq,
    // operator - other
    dot,

    // delimiter
    l_paren,
    r_paren,
    semicolon,

    // literal
    number,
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

            // operator - arithmetic
            .plus => .operator,
            .minus => .operator,
            .star => .operator,
            .slash => .operator,
            .percent => .operator,

            // operator - assignment
            .eq => .operator,
            // operator - other
            .dot => .operator,

            // delimiter
            .l_paren => .delimiter,
            .r_paren => .delimiter,
            .semicolon => .delimiter,

            // literal
            .number => .literal,
            .string => .literal,

            //special
            .space => .special,
            .indent => .special,
            .newline => .special,
            .eof => .special,
            .invalid => .special,
        };
    }

    pub fn operatorCategory(self: TokenKind) OperatorCategory {
        return switch (self) {
            .identifier => .invalid,

            // keyword
            .print => .invalid,
            .val => .invalid,

            // operator - arithmetic
            .plus => .arithmetic,
            .minus => .arithmetic,
            .star => .arithmetic,
            .slash => .arithmetic,
            .percent => .arithmetic,

            // operator - assignment
            .eq => .assignment,
            // operator - other
            .dot => .other,

            // delimiter
            .l_paren => .invalid,
            .r_paren => .invalid,
            .semicolon => .invalid,

            // literal
            .number => .invalid,
            .string => .invalid,

            //special
            .space => .invalid,
            .indent => .invalid,
            .newline => .invalid,
            .eof => .invalid,
            .invalid => .invalid,
        };
    }
};

const kw_lookup = std.StaticStringMap(TokenKind).initComptime(.{
    .{ "print", TokenKind.print },
    .{ "val", TokenKind.val },
});
