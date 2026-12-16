const std = @import("std");
const AbstractSyntaxTree = @import("compiler/syntax/ast.zig").AbstractSyntaxTree;
const scanning = @import("compiler/syntax/scanning.zig");
const parsing = @import("compiler/syntax/parsing/index.zig");
const Repl = @import("tooling/repl.zig").Repl;

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    if (args.len < 2) {
        var repl = Repl.init(init.gpa, init.io);
        defer repl.deinit();
        try repl.start();
        return;
    }

    const path = args[1];
    const source = try std.Io.Dir.cwd().readFileAlloc(init.io, path, init.gpa, .limited(10 * 1024 * 1024));
    var ast = AbstractSyntaxTree.initOwned(init.gpa, source);
    defer ast.deinit();

    try scanning.tokenize(&ast, false);
    try parsing.parse(&ast, false);
    ast.printErrors();
}
