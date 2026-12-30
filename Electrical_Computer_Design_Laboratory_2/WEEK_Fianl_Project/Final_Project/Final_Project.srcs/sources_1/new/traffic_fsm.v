`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: traffic_fsm
// Description: phase FSM and sequence position of the traffic lights
//              (part of traffic_ctrl; timing comes from traffic_timer)
//
// ==============================================================================
//  1. Sequences
// ==============================================================================
//   day   (08:00 ~ 23:00) : A -> D -> F -> E -> G -> E -> (A ...)   5 s each
//   night (23:00 ~ 08:00) : B -> A -> C -> A -> E -> H -> (B ...)  10 s each
//
//   The running sequence is (seq_night, idx):
//     seq_night = 0 : day sequence,  1 : night sequence
//     idx       = position in the sequence, 0 ~ 5
//   seq_letter(seq_night, idx) gives the state letter (A = 0 ... H = 7).
//
//   Day / night change: is_day (from the clock) is checked only when the
//   current state (plus its yellow) ends. If the clock moved into the other
//   period, the next state is the FIRST state of the other sequence
//   (day -> night: B, night -> day: A). Otherwise idx just goes +1.
//
// ==============================================================================
//  2. Phases (the FSM register "phase")
// ==============================================================================
//
//      reset
//        |
//        v
//    P_START --(1 clock: pick day/night sequence from the clock)--+
//                                                                 |
//        +--------------------------------------------------------+
//        v
//    +--------+  state time over   +--------+  1 s over
//    | P_RUN  | -----------------> | P_YEL  | ---------> P_RUN (next state)
//    | 5/10 s |                    |  1 s   |
//    +--------+                    +--------+
//        |  emergency button            |  emergency button
//        +----------------+-------------+
//                         v
//                    +---------+  1 s   +-------+  15 s  +---------+  1 s
//                    | P_EMG_Y | -----> | P_EMG | -----> | P_RET_Y | ----> P_RUN
//                    |  1 s    |        |  A    |        |  1 s    |   (same state as
//                    +---------+        +-------+        +---------+    before, timer
//                    yellow to A        state A          yellow back    restarted)
//
//   P_RUN   : shows the current state. Pedestrian greens that turn red in the
//             next state blink in the second half of the state time.
//   P_YEL   : 1 s yellow between two states (added after the 5 / 10 s).
//   P_EMG_Y : the "1 second after the button" of the emergency rule; it is a
//             yellow from the current state to state A.
//   P_EMG   : emergency vehicle South -> North: state A for 15 s.
//   P_RET_Y : 1 s yellow from A back to the original state.
//             seq_night / idx are not touched during the emergency, so after
//             P_RET_Y the original state runs again with a fresh 5 / 10 s.
//             The clock (time_keeper) is independent and never stops.
//
//   The button is accepted in P_RUN and P_YEL only. Pressing it again while
//   the emergency is already running does nothing.
//
//   Phase length in 0.5 s steps: day state 10, night state 20,
//   yellow 2, emergency A 30.
//
// ==============================================================================
//  3. Which two states the lamps are made from
// ==============================================================================
//   from_letter = state shown now, to_letter = state that comes next:
//     P_RUN   : current         -> next (live from the clock, for the blinking)
//     P_YEL   : current         -> next (latched when P_RUN ended)
//     P_EMG_Y : current         -> A
//     P_EMG   : A               -> current (where the lights go back to)
//     P_RET_Y : A               -> current
//////////////////////////////////////////////////////////////////////////////////


// clk        : system clock
// rst        : active-low reset
// is_day     : 1 = clock is in 08:00 ~ 23:00 (from time_keeper)
// emg_btn    : one clock pulse = emergency button pressed
// phase_done : one clock pulse = the current phase is over (from traffic_timer)
// phase_len  : length of the current phase in 0.5 s steps (to traffic_timer)
// timer_clr  : 1 = restart the timer (first clock after reset, or emergency
//              accepted; the timer also restarts itself at phase_done)
// from_letter: state shown now (0 = A ... 7 = H)
// to_letter  : state that comes next
// yellow     : 1 = yellow phase (P_YEL, P_EMG_Y, P_RET_Y): mix from / to as yellow
// lamp_en    : 0 = all lamps off (P_START, one clock after reset)
// disp_letter: state letter for the LCD
// emg_active : 1 while the emergency mode (P_EMG_Y, P_EMG, P_RET_Y) runs
module traffic_fsm(clk, rst, is_day, emg_btn, phase_done,
                   phase_len, timer_clr, from_letter, to_letter, yellow, lamp_en,
                   disp_letter, emg_active);

input clk, rst;
input is_day;           // from time_keeper (main -> traffic_ctrl -> here)
input emg_btn;          // from oneshot_universal O_MAIN in main (-> traffic_ctrl -> here)
input phase_done;       // from traffic_timer TMR
output reg [4:0] phase_len;
output timer_clr;
output reg [2:0] from_letter, to_letter;
output yellow;
output lamp_en;
output [2:0] disp_letter;
output emg_active;

// ------------------------------------------------------------------
// constants
// ------------------------------------------------------------------
// phase length in 0.5 s steps
localparam [4:0] DAY_STEPS   = 5'd10,   //  5 s = 0.5s * 10
                 NIGHT_STEPS = 5'd20,   // 10 s
                 YEL_STEPS   = 5'd2,    //  1 s
                 EMG_STEPS   = 5'd30;   // 15 s

// phases
localparam [2:0] P_START = 3'd0,
                 P_RUN   = 3'd1,
                 P_YEL   = 3'd2,
                 P_EMG_Y = 3'd3,
                 P_EMG   = 3'd4,
                 P_RET_Y = 3'd5;

// state letters
localparam [2:0] L_A = 3'd0, L_B = 3'd1, L_C = 3'd2, L_D = 3'd3,
                 L_E = 3'd4, L_F = 3'd5, L_G = 3'd6, L_H = 3'd7;

// ------------------------------------------------------------------
// sequence tables
// ------------------------------------------------------------------
// day   : idx 0~5 = A D F E G E
// night : idx 0~5 = B A C A E H
function [2:0] seq_letter;
input       night;
input [2:0] i;
begin
    if(!night) // DAY
        case(i)
            3'd0 : seq_letter = L_A;
            3'd1 : seq_letter = L_D;
            3'd2 : seq_letter = L_F;
            3'd3 : seq_letter = L_E;
            3'd4 : seq_letter = L_G;
            default : seq_letter = L_E;
        endcase
    else
        case(i)
            3'd0 : seq_letter = L_B;
            3'd1 : seq_letter = L_A;
            3'd2 : seq_letter = L_C;
            3'd3 : seq_letter = L_A;
            3'd4 : seq_letter = L_E;
            default : seq_letter = L_H;
        endcase
end
endfunction

// ------------------------------------------------------------------
// registers
// ------------------------------------------------------------------
reg [2:0]  phase;
reg        seq_night;   // running sequence: 0 = day, 1 = night
reg [2:0]  idx;         // position in the running sequence
reg        nxt_night;   // next state, latched when P_RUN ends
reg [2:0]  nxt_idx;     //   (so a clock change during the yellow does not change it)

// ------------------------------------------------------------------
// phase length and timer restart
// ------------------------------------------------------------------
always @(*)
begin
    case(phase)
        P_RUN   : phase_len = seq_night ? NIGHT_STEPS : DAY_STEPS;
        P_EMG   : phase_len = EMG_STEPS;
        default : phase_len = YEL_STEPS;    // P_YEL, P_EMG_Y, P_RET_Y (P_START is 1 clock)
    endcase
end

// emergency button is accepted only in the normal phases
wire emg_accept = emg_btn && (phase == P_RUN || phase == P_YEL);

assign timer_clr = (phase == P_START) || emg_accept;

// ------------------------------------------------------------------
// next state of the sequence, computed live from the clock
// ------------------------------------------------------------------
//   live_night : sequence the clock asks for now (night = not day)
//   live_idx   : if that is the running sequence -> idx + 1 (5 wraps to 0)
//                if it is the other one          -> 0 (start of the other sequence)
wire       live_night = ~is_day;
wire [2:0] live_idx   = (live_night != seq_night) ? 3'd0 :
                        (idx == 3'd5)             ? 3'd0 : idx + 3'd1;

wire [2:0] cur_letter = seq_letter(seq_night, idx);

// ------------------------------------------------------------------
// main FSM: phase transitions, sequence position
// ------------------------------------------------------------------
always @(posedge clk or negedge rst)
begin
    if(!rst) begin
        phase     <= P_START;
        seq_night <= 1'b1; //night
        idx       <= 3'd0;
        nxt_night <= 1'b1;
        nxt_idx   <= 3'd0;
    end
    else begin
        case(phase)
            P_START : begin
                // first clock after reset: start the sequence of the current time
                seq_night <= ~is_day;
                idx       <= 3'd0;
                phase     <= P_RUN;
            end
            P_RUN : begin
                if(emg_accept)
                    phase <= P_EMG_Y;
                else if(phase_done) begin
                    nxt_night <= live_night;    // remember where to go after the yellow
                    nxt_idx   <= live_idx;
                    phase     <= P_YEL;
                end
            end
            P_YEL : begin
                if(emg_accept)
                    phase <= P_EMG_Y;           // original state = the one still shown (cur)
                else if(phase_done) begin
                    seq_night <= nxt_night;     // move to the next state
                    idx       <= nxt_idx;
                    phase     <= P_RUN;
                end
            end
            P_EMG_Y : if(phase_done) phase <= P_EMG;
            P_EMG   : if(phase_done) phase <= P_RET_Y;
            P_RET_Y : if(phase_done) phase <= P_RUN;   // seq_night / idx unchanged = original state
            default : phase <= P_START;
        endcase
    end
end

// ------------------------------------------------------------------
// which two states the lamps are made from
// ------------------------------------------------------------------
always @(*)
begin
    case(phase)
        P_RUN   : begin from_letter = cur_letter; to_letter = seq_letter(live_night, live_idx); end
        P_YEL   : begin from_letter = cur_letter; to_letter = seq_letter(nxt_night, nxt_idx);   end
        P_EMG_Y : begin from_letter = cur_letter; to_letter = L_A;                              end
        P_EMG   : begin from_letter = L_A;        to_letter = cur_letter;                       end
        P_RET_Y : begin from_letter = L_A;        to_letter = cur_letter;                       end
        default : begin from_letter = L_A;        to_letter = L_A;                              end
    endcase
end

assign yellow  = (phase == P_YEL) || (phase == P_EMG_Y) || (phase == P_RET_Y);
assign lamp_en = (phase != P_START);

// ------------------------------------------------------------------
// LCD information
// ------------------------------------------------------------------
// during the emergency A and the yellow after it, the LCD shows A;
// during P_EMG_Y the lights are still the old state (with yellow), so it shows that
assign disp_letter = (phase == P_EMG || phase == P_RET_Y) ? L_A : cur_letter;
assign emg_active  = (phase == P_EMG_Y) || (phase == P_EMG) || (phase == P_RET_Y);

endmodule
