// SPDX-License-Identifier: MIT
//
// One namespace per domain, one file per verb. main.zig reaches a handler
// file as `handlers.<domain>.<verb>`.
pub const items = struct {
    pub const list = @import("handlers/items/list.zig");
    pub const add = @import("handlers/items/add.zig");
    pub const remove = @import("handlers/items/remove.zig");
};

pub const tags = struct {
    pub const list = @import("handlers/tags/list.zig");
};
