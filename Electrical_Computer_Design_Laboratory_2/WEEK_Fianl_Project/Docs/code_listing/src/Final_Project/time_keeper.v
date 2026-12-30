`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: time_keeper
// Description: 배속과 +1 시간 버튼이 있는 "신호등 시각" 시계 (hh:mm:ss)
//
//   이 시계는 주간 / 야간만 정하고 LCD 1행에 표시된다.
//   신호 상태 시간(5 초, 10 초, 황색 1 초, 긴급 15 초)은 배속되지 않는다:
//   traffic_ctrl이 실제 시간으로 직접 센다.
//
//   배속 (scale_sel, DIP 스위치 SW3 SW2):
//     00 -> x1   : 50_000_000 클럭마다 시계 1 초 (실제 1 s)
//     01 -> x10  :  5_000_000 클럭마다 시계 1 초 (실제 0.1 s)
//     10 -> x100 :    500_000 클럭마다 시계 1 초 (실제 10 ms)
//     11 -> x200 :    250_000 클럭마다 시계 1 초 (실제 5 ms)
//   (CLK_HZ = 50 MHz 기준 숫자)
//
//   동작:
//     pre_cnt가 클럭을 센다. 선택된 배속의 한계값에 도달하면
//     sec_tick이 한 클럭 동안 1이 되고 pre_cnt는 0부터 다시 시작한다.
//     sec_tick이 sec를 올린다; sec 59 -> 0이면 min으로 올림;
//     min 59 -> 0이면 hour로 올림; hour 23 -> 0.
//     hour_inc (버튼의 한 클럭 펄스)는 hour에만 1을 더한다;
//     min과 sec는 유지된다 (예: 07:59:40 -> 08:59:40).
//
//   주간 / 야간 (실험에서 정한 대로 이 시계 기준):
//     주간 = 08:00:00 ~ 22:59:59   (8 <= hour < 23)
//     야간 = 23:00:00 ~ 07:59:59
//////////////////////////////////////////////////////////////////////////////////


// clk       : 시스템 클럭
// rst       : active-low 리셋 (시각이 INIT_HOUR:INIT_MIN:INIT_SEC로 돌아감)
// scale_sel : 배속, 0 = x1, 1 = x10, 2 = x100, 3 = x200
// hour_inc  : 한 클럭 펄스 -> hour + 1
// hour      : 0 ~ 23
// min       : 0 ~ 59
// sec       : 0 ~ 59
// is_day    : 1 = 주간 (08:00 ~ 23:00), 0 = 야간
module time_keeper(clk, rst, scale_sel, hour_inc, hour, min, sec, is_day);

parameter CLK_HZ    = 50_000_000;   // 클럭 주파수
parameter INIT_HOUR = 0;            // 리셋 후 시각
parameter INIT_MIN  = 0;
parameter INIT_SEC  = 0;

input clk, rst;
input [1:0] scale_sel;
input hour_inc;
output reg [4:0] hour;
output reg [5:0] min;
output reg [5:0] sec;
output is_day;

// ------------------------------------------------------------------
// 프리스케일러: (CLK_HZ / 배속) 클럭마다 sec_tick 한 번
// ------------------------------------------------------------------
reg [31:0] pre_cnt;
reg [31:0] pre_limit;           // tick이 발생하는 pre_cnt 값
wire sec_tick = (pre_cnt >= pre_limit);
// "==" 대신 ">=": pre_cnt가 이미 새 한계값보다 클 때 더 빠른 배속으로
// 바꾸면, pre_cnt가 2^32를 한 바퀴 돌 때까지 기다리지 않고
// 바로 tick이 발생한다.

always @(*)
begin
    case(scale_sel)
        2'd0    : pre_limit = CLK_HZ / 1   - 1;     // x1
        2'd1    : pre_limit = CLK_HZ / 10  - 1;     // x10
        2'd2    : pre_limit = CLK_HZ / 100 - 1;     // x100
        default : pre_limit = CLK_HZ / 200 - 1;     // x200
    endcase
end

always @(posedge clk or negedge rst)
begin
    if(!rst)
        pre_cnt <= 0;
    else if(sec_tick) // pre_cnt == pre_limit
        pre_cnt <= 0;
    else
        pre_cnt <= pre_cnt + 1;
end

// ------------------------------------------------------------------
// hh:mm:ss 카운터
// ------------------------------------------------------------------
wire sec_wrap = sec_tick && (sec == 59);    // 이 tick에서 sec 59 -> 0
wire min_wrap = sec_wrap && (min == 59);    // ... 그리고 min 59 -> 0

// hour + (분에서 올림) + (버튼). 둘이 같은 클럭에 올 수 있어서
// 합은 최대 hour + 2; 0 ~ 23 범위로 되돌린다.
wire [5:0] hour_sum = hour + min_wrap + hour_inc;

always @(posedge clk or negedge rst)
begin
    if(!rst) begin
        hour <= INIT_HOUR;
        min  <= INIT_MIN;
        sec  <= INIT_SEC;
    end
    else begin
        if(sec_tick)
            sec <= sec_wrap ? 0 : sec + 1;

        if(sec_wrap)
            min <= min_wrap ? 0 : min + 1;

        if(min_wrap || hour_inc)
            hour <= (hour_sum >= 24) ? hour_sum - 24 : hour_sum;
    end
end

assign is_day = (hour >= 8) && (hour < 23);

endmodule
