const std = @import("std");

/// Declares the `langbench` executable, the `run` step and the `test` step.
pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // The backtest itself, importable as a library.
    const langbench = b.addModule("langbench", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    // The command line program around it.
    const exe = b.addExecutable(.{
        .name = "langbench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "langbench", .module = langbench }},
        }),
    });
    b.installArtifact(exe);

    const run_exe = b.addRunArtifact(exe);
    run_exe.step.dependOn(b.getInstallStep());
    run_exe.addPassthruArgs();
    b.step("run", "Run the backtest").dependOn(&run_exe.step);

    // A test executable covers one module, so there are two of them.
    const test_step = b.step("test", "Run the unit tests");
    for ([_]*std.Build.Module{ langbench, exe.root_module }) |module| {
        const tests = b.addTest(.{ .root_module = module });
        test_step.dependOn(&b.addRunArtifact(tests).step);
    }
}
