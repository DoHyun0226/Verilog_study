`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: traffic_ctrl
// Description: 신호등 제어기 (주간 / 야간 순서, 황색,
//              보행자 점멸, 긴급 차량 모드)
//
// Dependencies: traffic_fsm.v, traffic_timer.v, lamp_mixer.v (-> lamp_pattern.v)
//
//   세 부분을 연결만 한다, 각자 할 일은 하나씩:
//     traffic_fsm   : 지금 어느 phase, 순서의 어느 상태인지
//                     (phase, seq_night / idx, 긴급, 주간 / 야간 전환)
//     traffic_timer : 얼마 동안: 0.5 s 단위, phase 끝, 점멸 타이밍
//                     (시계 배속을 따름)
//     lamp_mixer    : 램프에 무엇을 표시할지: from / to 상태를 황색으로
//                     또는 보행자 점멸과 함께 섞음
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
//   자세한 내용: 각 파일의 머리말 참고.
//////////////////////////////////////////////////////////////////////////////////


// clk        : 시스템 클럭
// rst        : active-low 리셋 (램프 전부 꺼짐)
// scale_sel  : 배속, 0 = x1, 1 = x10, 2 = x100, 3 = x200 (main에서 동기화됨)
// is_day     : 1 = 시계가 08:00 ~ 23:00 (time_keeper에서)
// emg_btn    : 한 클럭 펄스 = 긴급 버튼 눌림
// lamp       : 신호등 모듈로 가는 램프 24개 (배치: lamp_pattern.v 참고)
// disp_letter: LCD용 상태 문자 (0 = A ... 7 = H)
// emg_active : 긴급 모드 (P_EMG_Y, P_EMG, P_RET_Y) 동안 1
module traffic_ctrl(clk, rst, scale_sel, is_day, emg_btn, lamp, disp_letter, emg_active);

parameter CLK_HZ = 50_000_000;      // 클럭 주파수

input clk, rst;
input [1:0] scale_sel;
input is_day;
input emg_btn;
output [23:0] lamp;
output [2:0] disp_letter;
output emg_active;

// fsm <-> timer
wire [4:0] phase_len;   // 현재 phase의 길이 (0.5 s 단위)
wire       timer_clr;   // 타이머 재시작 (리셋, 긴급 수락)
wire       phase_done;  // phase의 마지막 클럭

// fsm -> 램프
wire [2:0] from_letter, to_letter;
wire       yellow;      // 황색 phase: from / to를 황색으로 섞음
wire       lamp_en;     // 0 = 램프 전부 꺼짐

// timer -> 램프
wire       second_half; // 보행자 점멸 구간
wire       blink_on;    // 점멸 위상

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
