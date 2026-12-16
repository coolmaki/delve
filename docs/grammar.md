# Grammar

This is the grammar for _delve_ as defined by a BNF (Backus Naur Form) style notation.

| Table of Contents                              |
|------------------------------------------------|
| [1. Legend](#legend)                           |
| [2. Lexical Grammar](#lexical-grammar)         |
| [3. Syntactical Grammar](#syntactical-grammar) |

## Legend

| Symbol             | Use          |
|--------------------|--------------|
| `::=`              | definition   |
| `\|`               | alternate    |
| `?`                | optional     |
| `*`                | zero or more |
| `+`                | one or more  |
| `(...)`            | group        |
| `'...'` or `"..."` | terminal     |

## Lexical Grammar

```bnf
DIGIT     ::= [0-9]
HEX_DIGIT ::= [0-9a-fA-F]
BIN_DIGIT ::= [01]

INT       ::= DIGIT ('_'? DIGIT)*
HEX_INT   ::= '0x' HEX_DIGIT ('_'? HEX_DIGIT)*
BIN_INT   ::= '0b' BIN_DIGIT ('_'? BIN_DIGIT)*
FLOAT     ::= INT '.' INT EXPONENT? | INT EXPONENT
EXPONENT  ::= [eE] '-'? INT

BOOL      ::= 'true' | 'false'

IDENT     ::= [a-zA-Z_] [a-zA-Z0-9_]*
```

## Syntactical Grammar

```bnf
expr     ::= or_expr

add_op   ::= '+' | '-'
mul_op   ::= '*' | '/' | '%'
neg_op   ::= '-'

add_expr ::= mul_expr (add_op mul_expr)*
mul_expr ::= neg_expr (mul_op neg_expr)*
neg_expr ::= neg_op neg_expr | primary

or_op    ::= 'or'
and_op   ::= 'and'
not_op   ::= 'not'
eq_op    ::= '==' | '!='
rel_op   ::= '<' | '<=' | '>' | '>='

or_expr  ::= and_expr (or_op and_expr)*
and_expr ::= not_expr (and_op not_expr)*
not_expr ::= not_op not_expr | eq_expr
eq_expr  ::= rel_expr (eq_op rel_expr)?
rel_expr ::= primary (rel_op primary)?

primary  ::=
  | INT
  | HEX_INT
  | BIN_INT
  | FLOAT
  | BOOL
  | IDENT
  | '(' expr ')'
```
