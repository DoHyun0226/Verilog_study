`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: lamp_mixer
// Description: 지금 표시하는 상태(from)와 다음에 올 상태(to)로부터
//              램프 24개를 만든다: 황색과 보행자 점멸
//              (traffic_ctrl의 일부)
//
// Dependencies: lamp_pattern.v
//
//   from_pat = 지금 표시하는 상태의 패턴
//   to_pat   = 다음에 올 상태의 패턴
//
//   황색 (yellow = 1), 차량 신호등마다:
//     RED    : from_pat 그대로 (적색등은 자기 녹색이 될 때까지 적색 유지)
//     YELLOW : 지금 켜져 있는 녹색이나 좌회전 램프가 다음 상태에서 꺼지면 켜짐
//     GREEN / LEFT : 두 상태 모두에서 켜진 램프만 켜진 채로 유지
//     예: A -> D, 북 : 녹색 -> (황색) -> 좌회전 화살표
//         B -> A, 북 : 녹색+좌회전 -> (녹색+황색) -> 녹색
//         E -> G, 동 : 녹색 -> (녹색, 황색 없음) -> 녹색+좌회전
//   황색, 보행자 신호등마다:
//     지금도 녹색이고 다음 상태에서도 녹색일 때만 녹색, 아니면 적색
//
//   황색이 아닐 때 (P_RUN / P_EMG), 지금 녹색이고 다음에 적색인 보행자 신호등:
//     phase 전반부 : 녹색
//     phase 후반부 : 점멸, 0.5 s 꺼짐 / 0.5 s 켜짐 (적색은 꺼진 채)
//   다음 상태에서도 녹색인 보행자 녹색등은 점멸하지 않는다.
//
//   램프는 레지스터에 저장되므로 출력에 글리치가 없다.
//////////////////////////////////////////////////////////////////////////////////


// clk        : 시스템 클럭
// rst        : active-low 리셋 (램프 전부 꺼짐)
// from_letter: 지금 표시하는 상태 (0 = A ... 7 = H)
// to_letter  : 다음에 올 상태
// yellow     : 1 = from / to를 황색으로 섞음
// lamp_en    : 0 = 램프 전부 꺼짐
// second_half: 1 = phase의 후반부 (traffic_timer에서)
// blink_on   : 후반부 안의 점멸 위상 (traffic_timer에서)
// lamp       : 신호등 모듈로 가는 램프 24개 (배치: lamp_pattern.v 참고)
module lamp_mixer(clk, rst, from_letter, to_letter, yellow, lamp_en, second_half, blink_on, lamp);

input clk, rst;
input [2:0] from_letter, to_letter;     // traffic_fsm FSM에서
input yellow;                           // traffic_fsm FSM에서
input lamp_en;                          // traffic_fsm FSM에서
input second_half;                      // traffic_timer TMR에서
input blink_on;                         // traffic_timer TMR에서
output reg [23:0] lamp;

localparam [1:0] P_G = 2'b01,   // 보행자 쌍 {RED, GREEN} = 녹색
                 P_R = 2'b10;   //                        = 적색

wire [23:0] from_pat, to_pat;
lamp_pattern LP_FROM(.letter(from_letter), .lamp(from_pat));
lamp_pattern LP_TO  (.letter(to_letter),   .lamp(to_pat));

// 황색일 때의 차량 신호등: {RED, YELLOW, GREEN, LEFT}
function [3:0] veh_yellow;
input [3:0] f;      // 지금
input [3:0] t;      // 다음
begin
    veh_yellow = { f[3],                        // 적색은 적색 유지
                   |(f[1:0] & ~t[1:0]),         // 녹색 / 좌회전 램프가 꺼지면 -> 황색
                   f[1:0] & t[1:0] };           // 두 상태 모두에 있는 녹색 / 좌회전은 유지
end
endfunction

// 황색일 때의 보행자 신호등: {RED, GREEN}
function [1:0] ped_yellow;
input [1:0] f;
input [1:0] t;
begin
    ped_yellow = (f == P_G && t == P_G) ? P_G : P_R;
end
endfunction

// P_RUN / P_EMG 동안의 보행자 신호등
function [1:0] ped_run;
input [1:0] f;
input [1:0] t;
input zone;         // phase의 후반부
input on;           // 점멸 위상
begin
    if(f == P_G && t != P_G && zone) // half_cnt >= half_point(traffic_timer.v)
        ped_run = {1'b0, on};           // 녹색 점멸, 적색 꺼짐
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
        // 차량 신호등: 4비트씩 [11:8] 북, [15:12] 남, [19:16] 서, [23:20] 동
        for(i = 0; i < 4; i = i + 1)
            lamp_next[8 + 4*i +: 4] = yellow ? veh_yellow(from_pat[8 + 4*i +: 4], to_pat[8 + 4*i +: 4])
                                             : from_pat[8 + 4*i +: 4];
        // 보행자 신호등: 2비트씩 [1:0] 북, [3:2] 남, [5:4] 서, [7:6] 동
        for(i = 0; i < 4; i = i + 1)
            lamp_next[2*i +: 2] = yellow ? ped_yellow(from_pat[2*i +: 2], to_pat[2*i +: 2])
                                         : ped_run(from_pat[2*i +: 2], to_pat[2*i +: 2], second_half, blink_on);
    end
end

// 램프를 레지스터에 저장 (출력에 글리치 없음)
always @(posedge clk or negedge rst)
begin
    if(!rst)
        lamp <= 24'd0;
    else
        lamp <= lamp_next;
end

endmodule
