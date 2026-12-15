const std = @import("std");
const Allocator = std.mem.Allocator;
const AbstractSyntaxTree = @import("syntax/ast.zig").AbstractSyntaxTree;
const Node = @import("syntax/ast.zig").Node;
const NodeKind = @import("syntax/ast.zig").NodeKind;
const Token = @import("syntax/tokens.zig").Token;
const TokenKind = @import("syntax/tokens.zig").Kind;

pub const Runtime = struct {
    gpa: Allocator,
    vars: std.StringHashMap(i32),

    pub fn init(gpa: Allocator) Runtime {
        return Runtime{
            .gpa = gpa,
            .vars = std.StringHashMap(i32).init(gpa),
        };
    }

    pub fn deinit(self: *Runtime) void {
        self.vars.deinit();
        self.* = undefined;
    }

    pub fn eval(self: *Runtime, ast: *AbstractSyntaxTree) RuntimeError!void {
        const start = ast.root.start;
        const end = start + ast.root.len;
        for (start..end) |ref| {
            const i = ast.node_references.items[ref];
            const node = ast.nodes.get(i);
            _ = try self.evalNode(ast, node);
        }
    }

    fn evalNode(self: *Runtime, ast: *AbstractSyntaxTree, node: Node) RuntimeError!i32 {
        return switch (node.kind) {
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

    fn evalNodeByRef(self: *Runtime, ast: *AbstractSyntaxTree, ref: Node.Index) RuntimeError!i32 {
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
