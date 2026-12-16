const Token = @import("tokens.zig").Token;

pub const SyntaxError = error{
    NotImplemented,
    OutOfMemory,
    UnexpectedCharacter,
    UnexpectedToken,
    UnterminatedString,
};

pub const SyntaxErrorDetails = struct {
    kind: SyntaxError,
    token: Token.Index,
};
