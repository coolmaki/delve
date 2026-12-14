const std = @import("std");

pub const Token = struct {
    kind: Kind,
    start: Index,
    end: Index,
    line: u32,
    column: u32,

    pub const Index = u32;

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
        print,
        val,
    };

    pub const Operator = enum {
        // arithmetic
        plus,
        minus,
        star,
        slash,
        percent,
        // assignment
        eq,
        // other
        dot,
    };

    pub const Delimiter = enum {
        l_paren,
        r_paren,
        semicolon,
    };

    pub const Literal = enum {
        number,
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

    pub fn equals(self: Kind, other: Kind) bool {
        return switch (self) {
            .keyword => |a| switch (other) {
                .keyword => |b| a == b,
                else => false,
            },
            .operator => |a| switch (other) {
                .operator => |b| a == b,
                else => false,
            },
            .delimiter => |a| switch (other) {
                .delimiter => |b| a == b,
                else => false,
            },
            .literal => |a| switch (other) {
                .literal => |b| a == b,
                else => false,
            },
            .identifier => switch (other) {
                .identifier => true,
                else => false,
            },
            .special => |a| switch (other) {
                .special => |b| a == b,
                else => false,
            },
            .@"error" => |a| switch (other) {
                .@"error" => |b| a == b,
                else => false,
            },
        };
    }
};

const kw_lookup = std.StaticStringMap(Kind).initComptime(.{
    .{ "print", Kind{ .keyword = .print } },
    .{ "val", Kind{ .keyword = .val } },
});
