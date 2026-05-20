const std = @import("std");
const unicode = @import("std").unicode;
const mem = std.mem;
const assert = std.debug.assert;
const expect = std.testing.expect;
const Allocator = mem.Allocator;

comptime {
    std.testing.refAllDecls(@This());
}

fn parse_line(line_content: []const u8) !?struct {
    key: []const u8,
    val: []const u8,
} {
    var tokenizer = std.mem.tokenizeAny(u8, line_content, "=");
    var key = tokenizer.next() orelse return null;
    var val = tokenizer.next() orelse return null;
    key = std.mem.trim(u8, key, " \t\r\n");
    val = std.mem.trim(u8, val, " \t\r\n");
    if (val.len > 1) if (val[0] == '"' or val[0] == '\'') {
        if (val[0] != val[val.len - 1]) return error.ValueMalformed;
        val = val[1 .. val.len - 1];
    };
    return .{
        .key = key,
        .val = val,
    };
}

fn parse_env_file_content(alloc: Allocator, path_content: []const u8) !StringMap {
    var reader = std.Io.Reader.fixed(path_content);
    var env_map = StringMap.init(alloc);
    while (try reader.takeDelimiter('\n')) |line| {
        const trimmed = std.mem.trimEnd(u8, line, "\r\n");
        if (try parse_line(trimmed)) |res| {
            const key = try alloc.dupe(u8, res.key);
            const val = try alloc.dupe(u8, res.val);
            try env_map.put(key, val);
        }
    }
    return env_map;
}

pub fn parse_key(key: []const u8, path_content: []const u8) !?[]const u8 {
    var reader = std.Io.Reader.fixed(path_content);
    while (try reader.takeDelimiter('\n')) |line| {
        const trimmed = std.mem.trimEnd(u8, line, "\r\n");
        if (try parse_line(trimmed)) |res| {
            if (std.mem.eql(u8, res.key, key)) {
                return res.val;
            }
        }
    }
    return null;
}

const StringMap = std.StringHashMap([]const u8);
pub const Env = @This();

vars: StringMap,
arena: std.heap.ArenaAllocator,

pub fn init(alloc: Allocator, file_content: []const u8) !Env {
    var arena = std.heap.ArenaAllocator.init(alloc);
    const vars = try parse_env_file_content(arena.allocator(), file_content);
    const env = Env{
        .vars = vars,
        .arena = arena,
    };
    return env;
}

pub fn deinit(env: *Env) void {
    env.arena.deinit();
}

pub fn get(self: *Env, key: []const u8) ?[]const u8 {
    return self.vars.get(key);
}

test "test" {
    const alloc = std.testing.allocator;
    const content = @embedFile(".env");
    var env: Env = try Env.init(alloc, content);
    defer env.deinit();
    try expect(env.get("no key") == null);
    try expect(std.mem.eql(u8, env.get("password").?, "mysecretpassword"));
    try expect(std.mem.eql(u8, env.get("number").?, "123"));
    try expect(std.mem.eql(u8, env.get("somekey").?, "somekey"));
    try expect(std.mem.eql(u8, env.get("keywith2spaces").?, "keywith2spaces  "));
    // std.debug.print("{s}\n", .{env.get("password").?});
}

test "test comptime" {
    // NOTE: use parse_key() if you need a key at comptime
    const content = @embedFile(".env");
    try expect(try Env.parse_key("no key", content) == null);
    const password = try Env.parse_key("password", content);
    try expect(std.mem.eql(u8, password.?, "mysecretpassword"));
}
