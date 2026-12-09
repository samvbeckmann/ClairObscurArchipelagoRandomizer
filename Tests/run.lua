package.path = "Scripts/?.lua;Tests/?.lua;" .. package.path
require("stubs")

require("test_regions")
require("test_runtime_state")
require("test_options")
require("test_storage")
require("test_merchants_locations")
require("test_shops")
require("test_item_receiver")
require("test_battle_deathlink")
require("test_deathlink_receive")
require("test_cosmetics")
require("test_items_handler")
require("test_gear_levels")
require("test_endless_tower_warp")
require("test_ap_client")

require("runner").report()