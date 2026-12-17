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

    pub fn increment(scanner: *ScannerPosition, consumed: u8) void {
        scanner.index += 1;

        if (consumed == '\n') {
            scanner.line += 1;
            scanner.column = 1;
        } else {
            scanner.column += 1;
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

    pub fn isAtEnd(scanner: Scanner) bool {
        return scanner.current.index >= scanner.source.len;
    }

    pub fn next(scanner: *Scanner) !Token {
        scanner.start = scanner.current;

        if (scanner.isAtEnd()) {
            return scanner.token(.eof);
        }

        const c = scanner.consume();

        return switch (c) {
            '(' => scanner.token(.l_paren),
            ')' => scanner.token(.r_paren),
            ';' => scanner.token(.semicolon),
            '+' => scanner.token(.plus),
            '-' => scanner.token(.minus),
            '*' => scanner.token(.star),
            '/' => scanner.token(.slash),
            '%' => scanner.token(.percent),
            '=' => scanner.tokenIfNextEqual('=', .eq_eq, .eq),
            '<' => scanner.tokenIfNextEqual('=', .lte, .lt),
            '>' => scanner.tokenIfNextEqual('=', .gte, .gt),
            ' ' => scanner.token(.space),
            '\n' => scanner.token(.newline),
            else => scanner.scanElse(c),
        };
    }

    fn fail(scanner: *Scanner, e: SyntaxError) !void {
        const diagnostic = SyntaxErrorDetails{
            .kind = e,
            .token = @intCast(scanner.ast.tokens.len),
        };

        try scanner.ast.errors.append(scanner.ast.gpa, diagnostic);
    }

    fn scanElse(scanner: *Scanner, c: u8) SyntaxError!Token {
        if (std.ascii.isAlphabetic(c) or c == '_') return scanner.scanIdentifierOrKeyword();
        if (std.ascii.isDigit(c)) return scanner.scanNumeric();
        return scanner.err(SyntaxError.UnexpectedCharacter);
    }

    fn scanIdentifierOrKeyword(scanner: *Scanner) Token {
        while (!scanner.isAtEnd()) {
            const c = scanner.peek(0);
            const is_match = std.ascii.isAlphabetic(c) or std.ascii.isDigit(c) or c == '_';

            if (!is_match) {
                break;
            }

            _ = scanner.consume();
        }

        const str = scanner.source[scanner.start.index..scanner.current.index];
        const kind = Token.parseKeyword(str) orelse .identifier;
        return scanner.token(kind);
    }

    fn scanString(scanner: *Scanner) !Token {
        while (!scanner.isAtEnd()) {
            const c = scanner.peek(0);

            if (c == '\n') {
                break;
            }

            _ = scanner.consume();

            if (c == '"') {
                return scanner.token(.string);
            }
        }

        return scanner.err(SyntaxError.UnterminatedString);
    }

    fn scanNumeric(scanner: *Scanner) Token {
        scanner.scanInt();

        const has_sep = scanner.scanDecimalSeparator();
        if (has_sep) scanner.scanInt();

        const has_exp = scanner.scanExponent();
        if (has_exp) scanner.scanInt();

        const kind = if (has_sep or has_exp) TokenKind.float else TokenKind.int;
        return scanner.token(kind);
    }

    fn scanInt(scanner: *Scanner) void {
        while (!scanner.isAtEnd()) {
            const c = scanner.peek(0);

            if (std.ascii.isDigit(c)) {
                _ = scanner.consume();
                continue;
            }

            if (c == '_' and std.ascii.isDigit(scanner.peek(1))) {
                _ = scanner.consume();
                _ = scanner.consume();
                continue;
            }

            break;
        }
    }

    fn scanDecimalSeparator(scanner: *Scanner) bool {
        const c0 = scanner.peek(0);
        const c1 = scanner.peek(1);
        const has_sep = c0 == '.' and std.ascii.isDigit(c1);

        if (has_sep) {
            _ = scanner.consume();
            _ = scanner.consume();
        }

        return has_sep;
    }

    fn scanExponent(scanner: *Scanner) bool {
        const c0 = scanner.peek(0);

        if (c0 != 'e' and c0 != 'E') return false;

        const c1 = scanner.peek(1);

        if (std.ascii.isDigit(c1)) {
            _ = scanner.consume();
            _ = scanner.consume();
            return true;
        }

        if (c1 == '-' and std.ascii.isDigit(scanner.peek(2))) {
            _ = scanner.consume();
            _ = scanner.consume();
            _ = scanner.consume();
            return true;
        }

        return false;
    }

    fn token(scanner: Scanner, kind: TokenKind) Token {
        return Token{
            .kind = kind,
            .start = scanner.start.index,
            .end = scanner.current.index,
            .line = scanner.start.line,
            .column = scanner.start.column,
        };
    }

    fn err(scanner: *Scanner, e: SyntaxError) !Token {
        try scanner.fail(e);
        return scanner.token(.invalid);
    }

    fn tokenIfNextEqual(scanner: *Scanner, c: u8, a: TokenKind, b: TokenKind) Token {
        const kind = if (scanner.consumeIfEqual(c)) a else b;
        return Token{
            .kind = kind,
            .start = scanner.start.index,
            .end = scanner.current.index,
            .line = scanner.start.line,
            .column = scanner.start.column,
        };
    }

    fn consume(scanner: *Scanner) u8 {
        if (scanner.isAtEnd()) {
            return 0;
        }

        const c = scanner.source[scanner.current.index];
        scanner.current.increment(c);
        return c;
    }

    fn consumeIfEqual(scanner: *Scanner, match: u8) bool {
        if (scanner.isAtEnd()) {
            return false;
        }

        const c = scanner.source[scanner.current.index];

        if (c != match) {
            return false;
        }

        scanner.current.increment(c);
        return true;
    }

    fn peek(scanner: *Scanner, n: Token.Index) u8 {
        const i = scanner.current.index + n;
        const exceeds_length = i >= scanner.source.len;
        return if (exceeds_length) 0 else scanner.source[i];
    }
};
