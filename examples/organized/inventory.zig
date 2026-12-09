// SPDX-License-Identifier: MIT

//! The domain code of the organized example: a tiny in-memory inventory. It
//! knows nothing about command lines; the handlers translate between the two.
const std = @import("std");

pub const Item = struct {
    name: []const u8,
    quantity: u32,
    tag: []const u8,
};

pub const Error = error{ NotFound, AlreadyExists, Full };

pub const Inventory = struct {
    buf: [32]Item = undefined,
    len: usize = 0,

    /// An inventory with a few items in it, so the example has data to show.
    pub fn seeded() Inventory {
        var inv: Inventory = .{};
        inv.add("bolts", 120, "hardware") catch unreachable;
        inv.add("nuts", 80, "hardware") catch unreachable;
        inv.add("glue", 4, "supplies") catch unreachable;
        return inv;
    }

    pub fn items(self: *const Inventory) []const Item {
        return self.buf[0..self.len];
    }

    pub fn add(self: *Inventory, name: []const u8, quantity: u32, tag: []const u8) Error!void {
        if (self.find(name) != null) return error.AlreadyExists;
        if (self.len == self.buf.len) return error.Full;
        self.buf[self.len] = .{ .name = name, .quantity = quantity, .tag = tag };
        self.len += 1;
    }

    pub fn remove(self: *Inventory, name: []const u8) Error!Item {
        const i = self.find(name) orelse return error.NotFound;
        const item = self.buf[i];
        std.mem.copyForwards(Item, self.buf[i .. self.len - 1], self.buf[i + 1 .. self.len]);
        self.len -= 1;
        return item;
    }

    fn find(self: *const Inventory, name: []const u8) ?usize {
        for (self.items(), 0..) |item, i| {
            if (std.mem.eql(u8, item.name, name)) return i;
        }
        return null;
    }
};
