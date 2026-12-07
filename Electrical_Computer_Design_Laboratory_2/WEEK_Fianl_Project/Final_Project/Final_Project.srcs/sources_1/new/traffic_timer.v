`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: traffic_timer
// Description: 0.5 s step timer of the traffic lights
//              (part of traffic_ctrl; follows the clock speed-up scale)
//
//   half_cyc : clocks in one 0.5 s step, picked by scale_sel
//                x1  : CLK_HZ / 2   (50 MHz: 25_000_000)
//                x10 : CLK_HZ / 20  (2_500_000)
//                x100: CLK_HZ / 200 (250_000)
//                x200: CLK_HZ / 400 (125_000)
//              Every phase length and the blinking are counted in 0.5 s
//              steps, so states, yellow and emergency all speed up together.
//   div_cnt  : counts clocks 0 ~ half_cyc-1
//   half_cnt : number of 0.5 s steps elapsed in the current phase
//   Both are cleared whenever a phase starts: at phase_done, and on clr
//   (first clock after reset, emergency button accepted, so "1 s after the
//   button" is exact).
//   A phase ends at the last clock of its last 0.5 s step (phase_done).
//   Scale changed in the middle of a phase: the steps already counted stay,
//   the rest of the phase runs at the new speed.
//
//   Pedestrian blinking (used by lamp_mixer):
//     second_half : the second half of the phase has started
//     blink_on    : off, on, off, on ... every 0.5 s inside the second half
//////////////////////////////////////////////////////////////////////////////////


// clk        : system clock
// rst        : active-low reset
// scale_sel  : speed-up, 0 = x1, 1 = x10, 2 = x100, 3 = x200 (synchronized in main)
// clr        : 1 = restart the timer (from traffic_fsm)
// phase_len  : length of the current phase in 0.5 s steps (from traffic_fsm)
// phase_done : one clock pulse at the last clock of the phase
// second_half: 1 = second half of the phase (pedestrian blinking zone)
// blink_on   : blink phase inside the second half (0 = off, 1 = on)
module traffic_timer(clk, rst, scale_sel, clr, phase_len, phase_done, second_half, blink_on);

parameter CLK_HZ = 50_000_000;      // clock frequency

input clk, rst;
input [1:0] scale_sel;  // from the 2-FF sync scale_s2 in main (-> traffic_ctrl -> here)
input clr;              // from traffic_fsm FSM (timer_clr)
input [4:0] phase_len;  // from traffic_fsm FSM
output phase_done;
output second_half;
output blink_on;

reg [31:0] div_cnt;     // clocks inside the current 0.5 s step
reg [4:0]  half_cnt;    // 0.5 s steps elapsed in the current phase

// clocks in one 0.5 s step for the selected scale
// (each value is a constant, so this is only a 4-way MUX, no divider)
reg [31:0] half_cyc;
always @(*)
begin
    case(scale_sel)
        2'd0    : half_cyc = CLK_HZ / 2;      // x1
        2'd1    : half_cyc = CLK_HZ / 20;     // x10
        2'd2    : half_cyc = CLK_HZ / 200;    // x100
        default : half_cyc = CLK_HZ / 400;    // x200
    endcase
    if(half_cyc == 0)
        half_cyc = 1;                       // at least 1 for a tiny CLK_HZ in sim
end

// ">=" instead of "==": if the scale is changed to a faster one while
// div_cnt is already above the new limit, the step still ends at once
// instead of waiting for div_cnt to wrap around 2^32 (86 s at 50 MHz).
wire half_tick  = (div_cnt >= half_cyc - 1);                    // last clock of a 0.5 s step
assign phase_done = half_tick && (half_cnt == phase_len - 1);   // last clock of the phase

// ------------------------------------------------------------------
// timer: restart at every phase change, else count
// ------------------------------------------------------------------
always @(posedge clk or negedge rst)
begin
    if(!rst) begin
        div_cnt  <= 0;
        half_cnt <= 0;
    end
    else if(clr || phase_done) begin
        div_cnt  <= 0;
        half_cnt <= 0;
    end
    else if(half_tick) begin
        div_cnt  <= 0;
        half_cnt <= half_cnt + 1;
    end
    else
        div_cnt <= div_cnt + 1;
end

// ------------------------------------------------------------------
// pedestrian blinking: second half of the phase
// ------------------------------------------------------------------
wire [4:0] half_point = phase_len >> 1;             // 5 (day), 10 (night), 15 (emergency)
wire [4:0] blink_step = half_cnt - half_point;      // 0, 1, 2, ... inside the second half
assign second_half = (half_cnt >= half_point);
assign blink_on    = blink_step[0];                 // off, on, off, on ... every 0.5 s

endmodule
