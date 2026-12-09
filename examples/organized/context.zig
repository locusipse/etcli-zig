// SPDX-License-Identifier: MIT

//! What every handler of the organized example needs besides its arguments.
//! main.zig builds one Context and passes it to the handler it runs.
const std = @import("std");
const Inventory = @import("inventory.zig").Inventory;

pub const Context = struct {
    out: *std.Io.Writer,
    inventory: *Inventory,
};
