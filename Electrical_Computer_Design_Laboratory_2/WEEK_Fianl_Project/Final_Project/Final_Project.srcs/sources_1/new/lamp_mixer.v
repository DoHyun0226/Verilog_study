`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: lamp_mixer
// Description: builds the 24 lamps from the state shown now (from) and the
//              state that comes next (to): yellow and pedestrian blinking
//              (part of traffic_ctrl)
//
// Dependencies: lamp_pattern.v
//
//   from_pat = pattern of the state shown now
//   to_pat   = pattern of the state that comes next
//
//   Yellow (yellow = 1), for each vehicle light:
//     RED    : stays as in from_pat (a red light stays red until its green)
//     YELLOW : on if a green or left lamp is on now and off in the next state
//     GREEN / LEFT : only lamps that are on in BOTH states stay on
//     e.g. A -> D, North : green -> (yellow) -> left arrow
//          B -> A, North : green+left -> (green+yellow) -> green
//          E -> G, East  : green -> (green, no yellow) -> green+left
//   Yellow, for each pedestrian light:
//     green only if it is green now AND in the next state, otherwise red
//
//   Not yellow (P_RUN / P_EMG), pedestrian light that is green now and red next:
//     first half of the phase : green
//     second half             : blinks, 0.5 s off / 0.5 s on (red stays off)
//   A pedestrian green that stays green in the next state does not blink.
//
//   The lamps are registered, so the outputs have no glitches.
//////////////////////////////////////////////////////////////////////////////////


// clk        : system clock
// rst        : active-low reset (all lamps off)
// from_letter: state shown now (0 = A ... 7 = H)
// to_letter  : state that comes next
// yellow     : 1 = mix from / to as a yellow
// lamp_en    : 0 = all lamps off
// second_half: 1 = second half of the phase (from traffic_timer)
// blink_on   : blink phase inside the second half (from traffic_timer)
// lamp       : 24 lamps to the traffic module (layout: see lamp_pattern.v)
module lamp_mixer(clk, rst, from_letter, to_letter, yellow, lamp_en, second_half, blink_on, lamp);

input clk, rst;
input [2:0] from_letter, to_letter;     // from traffic_fsm FSM
input yellow;                           // from traffic_fsm FSM
input lamp_en;                          // from traffic_fsm FSM
input second_half;                      // from traffic_timer TMR
input blink_on;                         // from traffic_timer TMR
output reg [23:0] lamp;

localparam [1:0] P_G = 2'b01,   // pedestrian pair {RED, GREEN} = green
                 P_R = 2'b10;   //                              = red

wire [23:0] from_pat, to_pat;
lamp_pattern LP_FROM(.letter(from_letter), .lamp(from_pat));
lamp_pattern LP_TO  (.letter(to_letter),   .lamp(to_pat));

// vehicle light during yellow: {RED, YELLOW, GREEN, LEFT}
function [3:0] veh_yellow;
input [3:0] f;      // now
input [3:0] t;      // next
begin
    veh_yellow = { f[3],                        // red stays red
                   |(f[1:0] & ~t[1:0]),         // a green / left lamp goes off -> yellow
                   f[1:0] & t[1:0] };           // green / left kept in both states
end
endfunction

// pedestrian light during yellow: {RED, GREEN}
function [1:0] ped_yellow;
input [1:0] f;
input [1:0] t;
begin
    ped_yellow = (f == P_G && t == P_G) ? P_G : P_R;
end
endfunction

// pedestrian light during P_RUN / P_EMG
function [1:0] ped_run;
input [1:0] f;
input [1:0] t;
input zone;         // second half of the phase
input on;           // blink phase
begin
    if(f == P_G && t != P_G && zone) // half_cnt >= half_point(traffic_timer.v)
        ped_run = {1'b0, on};           // green blinking, red off
    else
        ped_run = f;
end
endfunction

reg [23:0] lamp_next;
integer i;
always @(*)
begin
    lamp_next = 24'd0;
    if(lamp_en) begin
        // vehicle lights: nibbles at [11:8] N, [15:12] S, [19:16] W, [23:20] E
        for(i = 0; i < 4; i = i + 1)
            lamp_next[8 + 4*i +: 4] = yellow ? veh_yellow(from_pat[8 + 4*i +: 4], to_pat[8 + 4*i +: 4])
                                             : from_pat[8 + 4*i +: 4];
        // pedestrian lights: pairs at [1:0] N, [3:2] S, [5:4] W, [7:6] E
        for(i = 0; i < 4; i = i + 1)
            lamp_next[2*i +: 2] = yellow ? ped_yellow(from_pat[2*i +: 2], to_pat[2*i +: 2])
                                         : ped_run(from_pat[2*i +: 2], to_pat[2*i +: 2], second_half, blink_on);
    end
end

// register the lamps (no glitches on the outputs)
always @(posedge clk or negedge rst)
begin
    if(!rst)
        lamp <= 24'd0;
    else
        lamp <= lamp_next;
end

endmodule
