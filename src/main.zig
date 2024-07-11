const std = @import("std");

const zglfw = @import("zglfw");
const zgpu = @import("zgpu");
const wgpu = zgpu.wgpu;
const zgui = @import("zgui");

const window_title = "zig-gamedev: minimal zgpu zgui";

pub fn main() !void {
    try zglfw.init();
    defer zglfw.terminate();

    // Change current working directory to where the executable is located.
    {
        var buffer: [1024]u8 = undefined;
        const path = std.fs.selfExeDirPath(buffer[0..]) catch ".";
        std.posix.chdir(path) catch {};
    }

    zglfw.windowHintTyped(.client_api, .no_api);

    const window = try zglfw.Window.create(800, 500, window_title, null);
    defer window.destroy();
    defer zgui.plot.deinit();
    window.setSizeLimits(400, 400, -1, -1);

    var gpa_state = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    const gctx = try zgpu.GraphicsContext.create(
        gpa,
        .{
            .window = window,
            .fn_getTime = @ptrCast(&zglfw.getTime),
            .fn_getFramebufferSize = @ptrCast(&zglfw.Window.getFramebufferSize),
            .fn_getWin32Window = @ptrCast(&zglfw.getWin32Window),
            .fn_getX11Display = @ptrCast(&zglfw.getX11Display),
            .fn_getX11Window = @ptrCast(&zglfw.getX11Window),
            .fn_getWaylandDisplay = @ptrCast(&zglfw.getWaylandDisplay),
            .fn_getWaylandSurface = @ptrCast(&zglfw.getWaylandWindow),
            .fn_getCocoaWindow = @ptrCast(&zglfw.getCocoaWindow),
        },
        .{},
    );
    defer gctx.destroy(gpa);

    const scale_factor = scale_factor: {
        const scale = window.getContentScale();
        break :scale_factor @max(scale[0], scale[1]);
    };

    zgui.init(gpa);
    zgui.plot.init();
    defer zgui.deinit();

    zgui.backend.init(
        window,
        gctx.device,
        @intFromEnum(zgpu.GraphicsContext.swapchain_format),
        @intFromEnum(wgpu.TextureFormat.undef),
    );
    defer zgui.backend.deinit();

    zgui.getStyle().scaleAllSizes(scale_factor);

    {
        zgui.plot.getStyle().line_weight = 3.0;
        const plot_style = zgui.plot.getStyle();
        plot_style.marker = .circle;
        plot_style.marker_size = 5.0;
    }

    while (!window.shouldClose() and window.getKey(.escape) != .press) {
        zglfw.pollEvents();

        zgui.backend.newFrame(
            gctx.swapchain_descriptor.width,
            gctx.swapchain_descriptor.height,
        );

        // Set the starting window position and size to custom values
        zgui.setNextWindowPos(.{ .x = 20.0, .y = 20.0, .cond = .first_use_ever });
        zgui.setNextWindowSize(.{ .w = -1.0, .h = -1.0, .cond = .first_use_ever });

        if (zgui.begin("My window", .{})) {
            if (zgui.button("Press me!", .{ .w = 200.0 })) {
                std.debug.print("Button pressed\n", .{});
            }
        }
        if (zgui.collapsingHeader("Plot: Scatter", .{})) {
            zgui.plot.pushStyleVar1f(.{ .idx = .marker_size, .v = 3.0 });
            zgui.plot.pushStyleVar1f(.{ .idx = .marker_weight, .v = 1.0 });
            if (zgui.plot.beginPlot("Scatter Plot", .{ .flags = .{ .no_title = true } })) {
                zgui.plot.setupAxis(.x1, .{ .label = "xaxis" });
                zgui.plot.setupAxisLimits(.x1, .{ .min = 0, .max = 5 });
                zgui.plot.setupLegend(.{ .north = true, .east = true }, .{});
                zgui.plot.setupFinish();
                zgui.plot.plotScatterValues("y data", i32, .{ .v = &.{ 0, 1, 0, 1, 0, 1 } });
                zgui.plot.plotScatter("xy data", f32, .{
                    .xv = &.{ 0.1, 0.2, 0.5, 2.5 },
                    .yv = &.{ 0.1, 0.3, 0.5, 0.9 },
                });
                zgui.plot.endPlot();
            }
            zgui.plot.popStyleVar(.{ .count = 2 });
        }
        zgui.end();
        if (zgui.begin("Plot", .{})) {
            if (zgui.plot.beginPlot("Line Plot", .{ .h = -1.0 })) {
                zgui.plot.setupAxis(.x1, .{ .label = "xaxis" });
                zgui.plot.setupAxisLimits(.x1, .{ .min = 0, .max = 5 });
                zgui.plot.setupLegend(.{ .south = true, .west = true }, .{});
                zgui.plot.setupFinish();
                zgui.plot.plotLineValues("y data", i32, .{ .v = &.{ 0, 1, 0, 1, 0, 1 } });
                zgui.plot.plotLine("xy data", f32, .{
                    .xv = &.{ 0.1, 0.2, 0.5, 2.5 },
                    .yv = &.{ 0.1, 0.3, 0.5, 0.9 },
                });
                zgui.plot.endPlot();
            }
        }
        zgui.end();

        const swapchain_texv = gctx.swapchain.getCurrentTextureView();
        defer swapchain_texv.release();

        const commands = commands: {
            const encoder = gctx.device.createCommandEncoder(null);
            defer encoder.release();

            // GUI pass
            {
                const pass = zgpu.beginRenderPassSimple(encoder, .load, swapchain_texv, null, null, null);
                defer zgpu.endReleasePass(pass);
                zgui.backend.draw(pass);
            }

            break :commands encoder.finish(null);
        };
        defer commands.release();

        gctx.submit(&.{commands});
        _ = gctx.present();
    }
}
