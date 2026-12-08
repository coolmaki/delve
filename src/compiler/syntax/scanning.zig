const std = @import("std");
const tokens = @import("tokens.zig");
const AbstractSyntaxTree = @import("ast.zig").AbstractSyntaxTree;

pub fn tokenize(ast: *AbstractSyntaxTree, comptime debug: bool) !void {
    var scanner = Scanner.init(ast.source);
    while (true) {
        const token = scanner.next();

        const skip = switch (token.kind) {
            .special => |s| switch (s) {
                .eof => false,
                else => true,
            },
            .@"error" => true,
            else => false,
        };

        if (skip) {
            continue;
        }

        try ast.tokens.append(ast.gpa, token);

        if (debug) {
            token.debug(ast.source);
        }

        const is_eof = switch (token.kind) {
            .special => |s| switch (s) {
                .eof => true,
                else => false,
            },
            else => false,
        };

        if (is_eof) {
            break;
        }
    }
}

const ScannerPosition = struct {
    index: u32,
    line: u32,
    column: u32,

    pub fn init() ScannerPosition {
        return ScannerPosition{
            .index = 0,
            .line = 1,
            .column = 1,
        };
    }

    pub fn increment(self: *ScannerPosition, consumed: u8) void {
        self.index += 1;

        if (consumed == '\n') {
            self.line += 1;
            self.column = 1;
        } else {
            self.column += 1;
        }
    }
};

const Scanner = struct {
    source: []const u8,
    start: ScannerPosition,
    current: ScannerPosition,

    pub fn init(source: []const u8) Scanner {
        return Scanner{
            .source = source,
            .start = ScannerPosition.init(),
            .current = ScannerPosition.init(),
        };
    }

    pub fn isAtEnd(self: Scanner) bool {
        return self.current.index >= self.source.len;
    }

    pub fn next(self: *Scanner) tokens.Token {
        self.start = self.current;

        if (self.isAtEnd()) {
            return self.token(.{ .special = .eof });
        }

        const c = self.consume();

        return switch (c) {
            '(' => self.token(.{ .delimiter = .l_paren }),
            ')' => self.token(.{ .delimiter = .r_paren }),
            '{' => self.token(.{ .delimiter = .l_brace }),
            '}' => self.token(.{ .delimiter = .r_brace }),
            ',' => self.token(.{ .delimiter = .comma }),
            ';' => self.token(.{ .delimiter = .semicolon }),
            ':' => self.token(.{ .delimiter = .colon }),
            '+' => self.token(.{ .operator = .plus }),
            '-' => self.token(.{ .operator = .minus }),
            '*' => self.token(.{ .operator = .star }),
            '/' => self.token(.{ .operator = .slash }),
            '%' => self.token(.{ .operator = .percent }),
            '=' => self.tokenIfNextEqual('=', .{ .operator = .eq_eq }, .{ .operator = .eq }),
            '!' => self.tokenIfNextEqual('=', .{ .operator = .bang_eq }, .{ .operator = .bang }),
            '<' => self.tokenIfNextEqual('=', .{ .operator = .lt_eq }, .{ .operator = .lt }),
            '>' => self.tokenIfNextEqual('=', .{ .operator = .gt_eq }, .{ .operator = .gt }),
            '.' => self.token(.{ .operator = .dot }),
            '|' => self.token(.{ .operator = .pipe }),
            ' ' => self.token(.{ .special = .space }),
            '\n' => self.token(.{ .special = .newline }),
            '"' => self.scanString(),
            else => if (std.ascii.isAlphabetic(c)) self.scanIdentifierOrKeyword() else if (std.ascii.isDigit(c)) self.scanNumber() else self.token(.{ .@"error" = tokens.Kind.Error.UnknownCharacter }),
        };
    }

    fn scanIdentifierOrKeyword(self: *Scanner) tokens.Token {
        while (!self.isAtEnd()) {
            const c = self.peek(0);

            if (!std.ascii.isAlphabetic(c)) {
                break;
            }

            _ = self.consume();
        }

        const lexeme = self.source[self.start.index..self.current.index];
        const kind = tokens.Token.parseKeyword(lexeme) orelse .identifier;
        return self.token(kind);
    }

    fn scanString(self: *Scanner) tokens.Token {
        while (!self.isAtEnd()) {
            const c = self.peek(0);

            if (c == '\n') {
                break;
            }

            _ = self.consume();

            if (c == '"') {
                return self.token(.{ .literal = .string });
            }
        }

        return self.token(.{ .@"error" = tokens.Kind.Error.UnterminatedString });
    }

    fn scanNumber(self: *Scanner) tokens.Token {
        while (!self.isAtEnd()) {
            const c = self.peek(0);

            if (!std.ascii.isDigit(c)) {
                break;
            }

            _ = self.consume();
        }

        const c0 = self.peek(0);
        const c1 = self.peek(1);

        if (c0 == '.' and std.ascii.isDigit(c1)) {
            _ = self.consume();
            _ = self.consume();
            while (!self.isAtEnd()) {
                const c = self.peek(0);

                if (!std.ascii.isDigit(c)) {
                    break;
                }

                _ = self.consume();
            }
        }

        return self.token(.{ .literal = .number });
    }

    fn token(self: Scanner, kind: tokens.Kind) tokens.Token {
        return tokens.Token{
            .kind = kind,
            .start = self.start.index,
            .end = self.current.index,
            .line = self.start.line,
            .column = self.start.column,
        };
    }

    fn tokenIfNextEqual(self: *Scanner, c: u8, a: tokens.Kind, b: tokens.Kind) tokens.Token {
        const kind = if (self.consumeIfEqual(c)) a else b;
        return tokens.Token{
            .kind = kind,
            .start = self.start.index,
            .end = self.current.index,
            .line = self.start.line,
            .column = self.start.column,
        };
    }

    fn consume(self: *Scanner) u8 {
        if (self.isAtEnd()) {
            return 0;
        }

        const c = self.source[self.current.index];
        self.current.increment(c);
        return c;
    }

    fn consumeIfEqual(self: *Scanner, match: u8) bool {
        if (self.isAtEnd()) {
            return false;
        }

        const c = self.source[self.current.index];

        if (c != match) {
            return false;
        }

        self.current.increment(c);
        return true;
    }

    fn peek(self: *Scanner, n: usize) u8 {
        const i = self.current.index + n;
        const exceeds_length = i >= self.source.len;
        return if (exceeds_length) 0 else self.source[i];
    }
};
