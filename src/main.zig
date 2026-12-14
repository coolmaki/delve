const std = @import("std");
const AbstractSyntaxTree = @import("compiler/syntax/ast.zig").AbstractSyntaxTree;
const scanning = @import("compiler/syntax/scanning.zig");
const parsing = @import("compiler/syntax/parsing.zig");

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    if (args.len < 2) {
        std.log.err("A file path must be provided.", .{});
        std.process.exit(1);
    }

    const path = args[1];
    const source = try std.Io.Dir.cwd().readFileAlloc(init.io, path, init.gpa, .limited(10 * 1024 * 1024));
    var ast = AbstractSyntaxTree.initOwned(init.gpa, source);
    defer ast.deinit();

    try scanning.tokenize(&ast, false);
    try parsing.parse(&ast, true);
}
