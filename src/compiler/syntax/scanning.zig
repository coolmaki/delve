const std = @import("std");

const errors = @import("errors.zig");
const SyntaxError = errors.SyntaxError;
const SyntaxErrorDetails = errors.SyntaxErrorDetails;

const tokens = @import("tokens.zig");
const Token = tokens.Token;
const TokenKind = tokens.TokenKind;

const AbstractSyntaxTree = @import("ast.zig").AbstractSyntaxTree;

pub fn tokenize(ast: *AbstractSyntaxTree, comptime debug: bool) !void {
    var scanner = Scanner.init(ast, ast.source);
    while (true) {
        const token = try scanner.next();

        try ast.tokens.append(ast.gpa, token);

        if (debug) {
            token.debug(ast.source);
        }

        if (token.kind == .eof) {
            break;
        }
    }
}

const ScannerPosition = struct {
    index: Token.Index,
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
    ast: *AbstractSyntaxTree,
    source: []const u8,
    start: ScannerPosition,
    current: ScannerPosition,

    pub fn init(ast: *AbstractSyntaxTree, source: []const u8) Scanner {
        return Scanner{
            .ast = ast,
            .source = source,
            .start = ScannerPosition.init(),
            .current = ScannerPosition.init(),
        };
    }

    pub fn isAtEnd(self: Scanner) bool {
        return self.current.index >= self.source.len;
    }

    pub fn next(self: *Scanner) !Token {
        self.start = self.current;

        if (self.isAtEnd()) {
            return self.token(.eof);
        }

        const c = self.consume();

        return switch (c) {
            '(' => self.token(.l_paren),
            ')' => self.token(.r_paren),
            ';' => self.token(.semicolon),
            '+' => self.token(.plus),
            '-' => self.token(.minus),
            '*' => self.token(.star),
            '/' => self.token(.slash),
            '%' => self.token(.percent),
            '=' => self.token(.eq),
            ' ' => self.token(.space),
            '\n' => self.token(.newline),
            else => if (std.ascii.isAlphabetic(c)) self.scanIdentifierOrKeyword() else if (std.ascii.isDigit(c)) self.scanNumber() else self.err(SyntaxError.UnexpectedCharacter),
        };
    }

    fn fail(self: *Scanner, e: SyntaxError) !void {
        const diagnostic = SyntaxErrorDetails{
            .kind = e,
            .token = @intCast(self.ast.tokens.len),
        };

        try self.ast.errors.append(self.ast.gpa, diagnostic);
    }

    fn scanIdentifierOrKeyword(self: *Scanner) Token {
        while (!self.isAtEnd()) {
            const c = self.peek(0);

            if (!std.ascii.isAlphabetic(c)) {
                break;
            }

            _ = self.consume();
        }

        const lexeme = self.source[self.start.index..self.current.index];
        const kind = Token.parseKeyword(lexeme) orelse .identifier;
        return self.token(kind);
    }

    fn scanString(self: *Scanner) !Token {
        while (!self.isAtEnd()) {
            const c = self.peek(0);

            if (c == '\n') {
                break;
            }

            _ = self.consume();

            if (c == '"') {
                return self.token(.string);
            }
        }

        return self.err(SyntaxError.UnterminatedString);
    }

    fn scanNumber(self: *Scanner) Token {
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

        return self.token(.number);
    }

    fn token(self: Scanner, kind: TokenKind) Token {
        return Token{
            .kind = kind,
            .start = self.start.index,
            .end = self.current.index,
            .line = self.start.line,
            .column = self.start.column,
        };
    }

    fn err(self: *Scanner, e: SyntaxError) !Token {
        try self.fail(e);
        return self.token(.invalid);
    }

    fn tokenIfNextEqual(self: *Scanner, c: u8, a: TokenKind, b: TokenKind) Token {
        const kind = if (self.consumeIfEqual(c)) a else b;
        return Token{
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

    fn peek(self: *Scanner, n: Token.Index) u8 {
        const i = self.current.index + n;
        const exceeds_length = i >= self.source.len;
        return if (exceeds_length) 0 else self.source[i];
    }
};
