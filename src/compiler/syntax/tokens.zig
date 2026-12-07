const std = @import("std");

pub const Token = struct {
    kind: Kind,
    start: u32,
    end: u32,
    line: u32,
    column: u32,

    pub fn parseKeyword(str: []const u8) ?Kind {
        return kw_lookup.get(str);
    }

    pub fn debug(self: Token, source: []const u8) void {
        const value = source[self.start..self.end];

        switch (self.kind) {
            .keyword => |kw| std.debug.print("(ln{d}, col{d}) {s} <{s}:{s}>\n", .{ self.line, self.column, value, @tagName(self.kind), @tagName(kw) }),
            .literal => |lit| std.debug.print("(ln{d}, col{d}) {s} <{s}:{s}>\n", .{ self.line, self.column, value, @tagName(self.kind), @tagName(lit) }),
            .special => |spc| std.debug.print("(ln{d}, col{d}) {s} <{s}:{s}>\n", .{ self.line, self.column, value, @tagName(self.kind), @tagName(spc) }),
            else => std.debug.print("(ln{d}, col{d}) {s} <{s}>\n", .{ self.line, self.column, value, @tagName(self.kind) }),
        }
    }
};

pub const Kind = union(enum) {
    keyword: Keyword,
    operator: Operator,
    delimiter: Delimiter,
    literal: Literal,
    identifier,
    special: Special,
    @"error": Error,

    pub const Keyword = enum {
        ref,
        val,
        @"const",
        @"var",
        def,
        @"if",
        @"else",
        @"and",
        @"or",
        match,
        true,
        false,
    };

    pub const Operator = enum {
        // arithmetic
        plus,
        minus,
        star,
        slash,
        percent,
        // comparison
        eq_eq,
        bang_eq,
        lt,
        lt_eq,
        gt,
        gt_eq,
        // logical
        bang,
        // assignment
        eq,
        // other
        dot,
        pipe,
    };

    pub const Delimiter = enum {
        l_paren,
        r_paren,
        l_brace,
        r_brace,
        l_bracket,
        r_bracket,
        comma,
        semicolon,
        colon,
    };

    pub const Literal = enum {
        number,
        string,
    };

    pub const Special = enum {
        space,
        indent,
        newline,
        eof,
    };

    pub const Error = error{
        UnterminatedString,
        UnknownCharacter,
    };
};

const kw_lookup = std.StaticStringMap(Kind).initComptime(.{
    .{ "ref", Kind{ .keyword = .ref } },
    .{ "val", Kind{ .keyword = .val } },
    .{ "const", Kind{ .keyword = .@"const" } },
    .{ "var", Kind{ .keyword = .@"var" } },
    .{ "def", Kind{ .keyword = .def } },
    .{ "if", Kind{ .keyword = .@"if" } },
    .{ "else", Kind{ .keyword = .@"else" } },
    .{ "and", Kind{ .keyword = .@"and" } },
    .{ "or", Kind{ .keyword = .@"or" } },
    .{ "match", Kind{ .keyword = .match } },
    .{ "true", Kind{ .keyword = .true } },
    .{ "false", Kind{ .keyword = .false } },
});
