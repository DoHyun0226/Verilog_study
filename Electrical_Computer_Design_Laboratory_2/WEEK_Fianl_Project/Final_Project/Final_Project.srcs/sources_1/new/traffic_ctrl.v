`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: traffic_ctrl
// Description: traffic light controller (day / night sequences, yellow,
//              pedestrian blinking, emergency vehicle mode)
//
// Dependencies: traffic_fsm.v, traffic_timer.v, lamp_mixer.v (-> lamp_pattern.v)
//
//   Only connects three parts, each with one job:
//     traffic_fsm   : which phase and which state of the sequence now
//                     (phase, seq_night / idx, emergency, day / night change)
//     traffic_timer : how long: 0.5 s steps, end of the phase, blink timing
//                     (follows the clock speed-up scale)
//     lamp_mixer    : what the lamps show: from / to state mixed as yellow
//                     or with pedestrian blinking
//
//                   is_day, emg_btn
//                         |
//                         v
//            +-------------------------+  from_letter, to_letter,
//            |       traffic_fsm       |  yellow, lamp_en          +------------+
//            |  phase, seq_night, idx  | ------------------------> | lamp_mixer | --> lamp
//            +-------------------------+                           +------------+
//              |  phase_len     ^  phase_done                          ^
//              |  timer_clr     |                                      |
//              v                |                                      |
//            +-------------------------+  second_half, blink_on        |
// scale_sel->|      traffic_timer      | ------------------------------+
//            |  div_cnt, half_cnt      |
//            +-------------------------+
//
//   Details: see the header of each file.
//////////////////////////////////////////////////////////////////////////////////


// clk        : system clock
// rst        : active-low reset (all lamps off)
// scale_sel  : speed-up, 0 = x1, 1 = x10, 2 = x100, 3 = x200 (synchronized in main)
// is_day     : 1 = clock is in 08:00 ~ 23:00 (from time_keeper)
// emg_btn    : one clock pulse = emergency button pressed
// lamp       : 24 lamps to the traffic module (layout: see lamp_pattern.v)
// disp_letter: state letter for the LCD (0 = A ... 7 = H)
// emg_active : 1 while the emergency mode (P_EMG_Y, P_EMG, P_RET_Y) runs
module traffic_ctrl(clk, rst, scale_sel, is_day, emg_btn, lamp, disp_letter, emg_active);

parameter CLK_HZ = 50_000_000;      // clock frequency

input clk, rst;
input [1:0] scale_sel;
input is_day;
input emg_btn;
output [23:0] lamp;
output [2:0] disp_letter;
output emg_active;

// fsm <-> timer
wire [4:0] phase_len;   // length of the current phase in 0.5 s steps
wire       timer_clr;   // restart the timer (reset, emergency accepted)
wire       phase_done;  // last clock of the phase

// fsm -> lamps
wire [2:0] from_letter, to_letter;
wire       yellow;      // yellow phase: mix from / to as yellow
wire       lamp_en;     // 0 = all lamps off

// timer -> lamps
wire       second_half; // pedestrian blinking zone
wire       blink_on;    // blink phase

traffic_fsm FSM(
    .clk(clk), .rst(rst), .is_day(is_day), .emg_btn(emg_btn), .phase_done(phase_done),
    .phase_len(phase_len), .timer_clr(timer_clr),
    .from_letter(from_letter), .to_letter(to_letter), .yellow(yellow), .lamp_en(lamp_en),
    .disp_letter(disp_letter), .emg_active(emg_active));

traffic_timer #(.CLK_HZ(CLK_HZ)) TMR(
    .clk(clk), .rst(rst), .scale_sel(scale_sel), .clr(timer_clr), .phase_len(phase_len),
    .phase_done(phase_done), .second_half(second_half), .blink_on(blink_on));

lamp_mixer MIX(
    .clk(clk), .rst(rst), .from_letter(from_letter), .to_letter(to_letter),
    .yellow(yellow), .lamp_en(lamp_en), .second_half(second_half), .blink_on(blink_on),
    .lamp(lamp));

endmodule
