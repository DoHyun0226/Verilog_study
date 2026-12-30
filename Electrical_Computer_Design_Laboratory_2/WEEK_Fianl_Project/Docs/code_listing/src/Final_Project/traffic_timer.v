`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: traffic_timer
// Description: 신호등의 0.5 s 단위 타이머
//              (traffic_ctrl의 일부; 시계 배속을 따름)
//
//   half_cyc : 0.5 s 한 단위의 클럭 수, scale_sel로 선택
//                x1  : CLK_HZ / 2   (50 MHz: 25_000_000)
//                x10 : CLK_HZ / 20  (2_500_000)
//                x100: CLK_HZ / 200 (250_000)
//                x200: CLK_HZ / 400 (125_000)
//              모든 phase 길이와 점멸은 0.5 s 단위로 세므로,
//              상태, 황색, 긴급이 모두 함께 빨라진다.
//   div_cnt  : 클럭을 0 ~ half_cyc-1 까지 셈
//   half_cnt : 현재 phase에서 지난 0.5 s 단위 수
//   둘 다 phase가 시작될 때마다 0이 된다: phase_done에서, 그리고 clr에서
//   (리셋 후 첫 클럭, 긴급 버튼 수락 -> "버튼 1 초 뒤"가 정확해짐).
//   phase는 마지막 0.5 s 단위의 마지막 클럭에서 끝난다 (phase_done).
//   phase 중간에 배속이 바뀌면: 이미 센 단위는 그대로 두고,
//   나머지 phase는 새 속도로 진행한다.
//
//   보행자 점멸 (lamp_mixer가 사용):
//     second_half : phase의 후반부가 시작됨
//     blink_on    : 후반부 안에서 0.5 s마다 꺼짐, 켜짐, 꺼짐, 켜짐 ...
//////////////////////////////////////////////////////////////////////////////////


// clk        : 시스템 클럭
// rst        : active-low 리셋
// scale_sel  : 배속, 0 = x1, 1 = x10, 2 = x100, 3 = x200 (main에서 동기화됨)
// clr        : 1 = 타이머 재시작 (traffic_fsm에서)
// phase_len  : 현재 phase의 길이, 0.5 s 단위 (traffic_fsm에서)
// phase_done : phase의 마지막 클럭에 한 클럭 펄스
// second_half: 1 = phase의 후반부 (보행자 점멸 구간)
// blink_on   : 후반부 안의 점멸 위상 (0 = 꺼짐, 1 = 켜짐)
module traffic_timer(clk, rst, scale_sel, clr, phase_len, phase_done, second_half, blink_on);

parameter CLK_HZ = 50_000_000;      // 클럭 주파수

input clk, rst;
input [1:0] scale_sel;  // main의 2-FF 동기화된 scale_s2에서 (-> traffic_ctrl -> 여기)
input clr;              // traffic_fsm FSM에서 (timer_clr)
input [4:0] phase_len;  // traffic_fsm FSM에서
output phase_done;
output second_half;
output blink_on;

reg [31:0] div_cnt;     // 현재 0.5 s 단위 안의 클럭 수
reg [4:0]  half_cnt;    // 현재 phase에서 지난 0.5 s 단위 수

// 선택된 배속에서 0.5 s 한 단위의 클럭 수
// (각 값이 상수라서 4-입력 MUX일 뿐, 나눗셈기 없음)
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
        half_cyc = 1;                       // 시뮬레이션의 아주 작은 CLK_HZ에서도 최소 1
end

// "==" 대신 ">=": div_cnt가 이미 새 한계값보다 클 때 더 빠른 배속으로
// 바꾸면, div_cnt가 2^32를 한 바퀴 돌 때까지(50 MHz에서 86 초)
// 기다리지 않고 그 단위가 바로 끝난다.
wire half_tick  = (div_cnt >= half_cyc - 1);                    // 0.5 s 단위의 마지막 클럭
assign phase_done = half_tick && (half_cnt == phase_len - 1);   // phase의 마지막 클럭

// ------------------------------------------------------------------
// 타이머: phase가 바뀔 때마다 재시작, 아니면 셈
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
// 보행자 점멸: phase의 후반부
// ------------------------------------------------------------------
wire [4:0] half_point = phase_len >> 1;             // 5 (주간), 10 (야간), 15 (긴급)
wire [4:0] blink_step = half_cnt - half_point;      // 후반부 안에서 0, 1, 2, ...
assign second_half = (half_cnt >= half_point);
assign blink_on    = blink_step[0];                 // 0.5 s마다 꺼짐, 켜짐, 꺼짐, 켜짐 ...

endmodule
