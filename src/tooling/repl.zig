const std = @import("std");
const Allocator = std.mem.Allocator;
const AbstractSyntaxTree = @import("../compiler/syntax/ast.zig").AbstractSyntaxTree;
const Node = @import("../compiler/syntax/ast.zig").Node;
const NodeKind = @import("../compiler/syntax/ast.zig").NodeKind;
const Token = @import("../compiler/syntax/tokens.zig").Token;
const TokenKind = @import("../compiler/syntax/tokens.zig").TokenKind;
const tokenize = @import("../compiler/syntax/scanning.zig").tokenize;
const parseExpression = @import("../compiler/syntax/parsing.zig").parseSingleExpression;

pub const Repl = struct {
    gpa: Allocator,
    io: std.Io,
    vars: std.StringHashMap(i32),

    pub fn init(gpa: Allocator, io: std.Io) Repl {
        return Repl{
            .gpa = gpa,
            .io = io,
            .vars = std.StringHashMap(i32).init(gpa),
        };
    }

    pub fn deinit(self: *Repl) void {
        self.vars.deinit();
        self.* = undefined;
    }

    pub fn start(self: *Repl) !void {
        var stdin_buf: [4096]u8 = undefined;
        var stdin_reader = std.Io.File.stdout().reader(self.io, &stdin_buf);
        const stdin = &stdin_reader.interface;

        var stdout_buf: [1024]u8 = undefined;
        var stdout_writer = std.Io.File.stdout().writer(self.io, &stdout_buf);
        const stdout = &stdout_writer.interface;

        while (true) {
            try stdout.writeAll("> ");
            try stdout.flush();

            const raw = stdin.takeDelimiterInclusive('\n') catch |err| switch (err) {
                error.EndOfStream => {
                    try stdout.writeAll("\n");
                    try stdout.flush();
                    return;
                },
                error.StreamTooLong => {
                    std.debug.print("error: line too long\n", .{});
                    return err;
                },
                else => return err,
            };

            const line = std.mem.trim(u8, raw, " \t\r\n");

            const exit = std.mem.eql(u8, line, "exit") or
                std.mem.eql(u8, line, "quit");

            if (exit) {
                break;
            }

            var ast = try AbstractSyntaxTree.initCopy(self.gpa, line);
            defer ast.deinit();

            try tokenize(&ast, false);
            try parseExpression(&ast, false);
            const expression = ast.nodes.get(ast.root);
            const result = try self.evaluate(&ast, expression);
            ast.printErrors();
            try stdout.print("{d}\n", .{result});
            try stdout.flush();
        }
    }

    fn evaluate(self: *Repl, ast: *AbstractSyntaxTree, node: Node) !i32 {
        return try self.evalNode(ast, node);
    }

    fn evalNode(self: *Repl, ast: *AbstractSyntaxTree, node: Node) RuntimeError!i32 {
        return switch (node.kind) {
            .program => RuntimeError.Unknown,
            .add => try self.evalNodeByRef(ast, node.children.start) + try self.evalNodeByRef(ast, node.children.start + 1),
            .sub => try self.evalNodeByRef(ast, node.children.start) - try self.evalNodeByRef(ast, node.children.start + 1),
            .mul => try self.evalNodeByRef(ast, node.children.start) * try self.evalNodeByRef(ast, node.children.start + 1),
            .div => @divFloor(try self.evalNodeByRef(ast, node.children.start), try self.evalNodeByRef(ast, node.children.start + 1)),
            .mod => @mod(try self.evalNodeByRef(ast, node.children.start), try self.evalNodeByRef(ast, node.children.start + 1)),
            .assign => {
                const token = ast.tokens.get(node.token);
                const key = ast.source[token.start..token.end];
                const value = try self.evalNodeByRef(ast, node.children.start);
                self.vars.putNoClobber(key, value) catch return RuntimeError.Unknown;
                return value;
            },
            .group => try self.evalNodeByRef(ast, node.children.start),
            .negate => -(try self.evalNodeByRef(ast, node.children.start)),
            .int_literal => try getTokenValue(ast, node.token),
            .variable => {
                const token = ast.tokens.get(node.token);
                const key = ast.source[token.start..token.end];
                return self.vars.get(key) orelse 0;
            },
            .print => {
                const value = try self.evalNodeByRef(ast, node.children.start);
                std.debug.print("{d}\n", .{value});
                return value;
            },
        };
    }

    fn evalNodeByRef(self: *Repl, ast: *AbstractSyntaxTree, ref: Node.Index) RuntimeError!i32 {
        const i = ast.node_references.items[ref];
        const node = ast.nodes.get(i);
        return self.evalNode(ast, node);
    }
};

fn getValue(ast: *AbstractSyntaxTree, child: Node.Index) RuntimeError!i32 {
    const node_index = ast.node_references.items[child];
    const token = ast.nodes.items(.token)[node_index];
    return try getTokenValue(ast, token);
}

fn getTokenValue(ast: *AbstractSyntaxTree, i: Token.Index) RuntimeError!i32 {
    const token = ast.tokens.get(i);
    const token_str = ast.source[token.start..token.end];
    return std.fmt.parseInt(i32, token_str, 10) catch return RuntimeError.Unknown;
}

const RuntimeError = error{
    Unknown,
};
