const Token = @import("tokens.zig").Token;

pub const SyntaxErrorKind = error{
    NotImplemented,
    OutOfMemory,
    UnexpectedCharacter,
    UnexpectedToken,
    UnterminatedString,
};

pub const SyntaxError = struct {
    kind: SyntaxErrorKind,
    token: Token.Index,
};
