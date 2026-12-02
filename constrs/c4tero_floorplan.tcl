#==============================================================================
# c4tero_floorplan.tcl - manual floorplan (hard macro) for the 64 C4TERO cells
# Reference: IEEE TCSI 72(2), 2025, Sec. III-A, Fig. 4a: "a macro is defined
#            for the TERO cell ... instances placed by constraining CCup0".
#
# Macro (relative to the anchor CCup0 at SLICE_X<up>Y<y>):
#   CCup0   CARRY4 @ (up,   y)     en FF BFF, pass LUT A6, lut1 B6/B5, lut3 D6
#   CCup1   CARRY4 @ (up,   y+1)   lut5 B6/B5, lut7 D6
#   CCdown0 CARRY4 @ (down, y)     en FF BFF, pass LUT A6, lut1 B6/B5, lut3 D6
#   CCdown1 CARRY4 @ (down, y+1)   lut5 B6/B5, lut7 D6
# The up branch sits in a CLBLL_L tile and the down branch in the SLICEL of the
# CLBLM_R tile on the other side of the INT_L | INT_R switch-matrix pair, so the
# two branches mirror each other across the switch matrices (as in Fig. 4a).
# Both branches use SLICEL sites. Every LUT input pin is locked so that the
# same physical pins are used in both branches.
#
# Variant (set c4tero_variant before sourcing; default = mirror_near, the
# variant with identical in-loop delays in reports/floorplan_comparison.txt):
#   mirror_far  : up = even slice of CLBLL_L, down = SLICEL of CLBLM_R
#   mirror_near : up = odd  slice of CLBLL_L, down = SLICEL of CLBLM_R
#   same_clb    : up = even, down = odd slice of the same CLBLL_L tile
# scripts/floorplan_explore.tcl implements all three and compares the delays.
#==============================================================================

if {![info exists c4tero_variant]} { set c4tero_variant mirror_near }
if {![info exists c4tero_en_pin_up]} { set c4tero_en_pin_up A1 }

# CLB groups: {CLBLL_L even slice X, CLBLM_R SLICEL X}. Rows avoid the die
# edge (Y0/Y1: edge routing measured up to 190 ps different) and the HCLK row
# of the clock region (no cell straddles Y24/Y25). 3 groups x 23 rows >= 64.
set c4tero_groups { {4 7} {36 39} {40 43} }
set c4tero_rows   {2 4 6 8 10 12 14 16 18 20 22 26 28 30 32 34 36 38 40 42 44 46 48}

# Same-tile-type mirror: CLBLM_L | INT_L | INT_R | CLBLM_R (SLICEL of each tile).
# Only two such groups exist on the XC7A35T: X13|X15 and X51|X53. Rows of the
# second clock region (Y50..Y99, HCLK row Y74/Y75) are used as well.
set c4tero_lm_groups { {13 15} {51 53} }
set c4tero_rows_r1   {52 54 56 58 60 62 64 66 68 70 72 76 78 80 82 84 86 88 90 92 94 96 98}

proc c4tero_slots {variant} {
    global c4tero_groups c4tero_rows c4tero_lm_groups c4tero_rows_r1
    set slots {}
    if {$variant eq "mirror_lm"} {
        foreach g $c4tero_lm_groups {
            foreach y [concat $c4tero_rows $c4tero_rows_r1] { lappend slots [list [lindex $g 0] [lindex $g 1] $y] }
        }
        return $slots
    }
    foreach g $c4tero_groups {
        set ll [lindex $g 0]; set lm [lindex $g 1]
        switch $variant {
            mirror_far  { set up $ll;           set dn $lm }
            mirror_near { set up [expr {$ll+1}]; set dn $lm }
            same_clb    { set up $ll;           set dn [expr {$ll+1}] }
            default     { error "unknown variant $variant" }
        }
        foreach y $c4tero_rows { lappend slots [list $up $dn $y] }
    }
    return $slots
}

proc c4tero_place_cell {i up dn y} {
    set c "u_array/gen_cells\[$i\].u_cell"
    set y1 [expr {$y + 1}]
    foreach {br x} [list up $up down $dn] {
        set s0 "SLICE_X${x}Y${y}"
        set s1 "SLICE_X${x}Y${y1}"
        set_property LOC $s0 [get_cells $c/CC_${br}0_inst]
        set_property LOC $s1 [get_cells $c/CC_${br}1_inst]
        foreach {cell site bel} [list \
            $c/lut0_${br}_inst  $s0 A6LUT \
            $c/lut1_${br}_s     $s0 B6LUT \
            $c/lut1_${br}_d     $s0 B5LUT \
            $c/lut3_${br}_inst  $s0 D6LUT \
            $c/lut5_${br}_s     $s1 B6LUT \
            $c/lut5_${br}_d     $s1 B5LUT \
            $c/lut7_${br}_inst  $s1 D6LUT \
            $c/en_ff_${br}_inst $s0 BFF   ] {
            set_property BEL $bel [get_cells $cell]
            set_property LOC $site [get_cells $cell]
        }
        set_property LOCK_PINS {I0:A1 I1:A2 I2:A3 I3:A4 I4:A5} [get_cells "$c/lut1_${br}_s $c/lut1_${br}_d $c/lut5_${br}_s $c/lut5_${br}_d"]
        set_property LOCK_PINS {I0:A1 I1:A2 I2:A3}                   [get_cells "$c/lut3_${br}_inst $c/lut7_${br}_inst"]
        # en pass LUT input pin: up branch may use a faster pin to compensate
        # the INT_L / INT_R wire difference (c4tero_en_pin_up, default A1)
        set pin [expr {$br eq "up" ? $::c4tero_en_pin_up : "A1"}]
        set_property LOCK_PINS "I0:$pin" [get_cells $c/lut0_${br}_inst]
    }
}

proc c4tero_floorplan {variant} {
    set slots [c4tero_slots $variant]
    for {set i 0} {$i < 64} {incr i} {
        lassign [lindex $slots $i] up dn y
        c4tero_place_cell $i $up $dn $y
    }
    # keep all other logic out of the PUF columns
    catch {delete_pblocks pb_c4tero}
    set pb [create_pblock pb_c4tero]
    set pairs {}
    foreach s [lrange $slots 0 63] { lappend pairs "[lindex $s 0] [lindex $s 1]" }
    foreach g [lsort -unique $pairs] {
        set x0 [expr {[lindex $g 0] - 1}]; set x1 [lindex $g 1]
        resize_pblock $pb -add "SLICE_X${x0}Y0:SLICE_X${x1}Y99"
    }
    add_cells_to_pblock $pb [get_cells -hierarchical -filter {NAME =~ u_array/gen_cells[*].u_cell}]
    set_property EXCLUDE_PLACEMENT 1 $pb
    puts ">> C4TERO floorplan '$variant' applied to 64 cells"
}

c4tero_floorplan $c4tero_variant
