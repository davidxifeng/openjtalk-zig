const std = @import("std");

/// Pure-Zig implementation of pyopenjtalk-plus 0.4.1.post10 core (MeCab v102 + OpenJTalk NJD + JPCommon + pyopenjtalk-plus rules).
pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod = b.addModule("openjtalk", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    mod.link_libc = true;

    const tests = b.addTest(.{ .root_module = mod });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run pure-Zig unit and mini-dictionary tests");
    test_step.dependOn(&run_tests.step);

    const oracle_mod = b.createModule(.{
        .root_source_file = b.path("tools/oracle.zig"),
        .target = target,
        .optimize = optimize,
    });
    oracle_mod.addImport("openjtalk", mod);
    const oracle_exe = b.addExecutable(.{
        .name = "openjtalk-oracle",
        .root_module = oracle_mod,
    });
    b.installArtifact(oracle_exe);
}
