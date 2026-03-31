# tt_um_systolic_array.sdc
# Custom constraints for LibreLane/OpenLane

# 1) Clock definition
# If LibreLane was previously using CLOCK_PERIOD=20 and CLOCK_PORT="clk",
# this matches that. Adjust the period if you ever change it in config.json.
create_clock -name clk -period 20 [get_ports clk]

# 2) Tell STA to ignore timing on the async SPI inputs (SCK, MOSI)
# These pins are sampled by explicit 2-FF synchronizers in the clk domain.
# The hold checks pad -> first FF are not meaningful for CDC; the synchronizer
# handles metastability/MTBF instead.
set_false_path -from [get_ports {ui_in[0] ui_in[1]}]

# 3) (Optional but reasonable) Ignore timing on the external rst_n pin itself.
# Internally you now use a reset synchronizer to create 'rst', so the external
# rst_n is really just an async control input to that synchronizer.
# Comment this out if you prefer to see recovery/removal reports instead.
set_false_path -from [get_ports rst_n]
