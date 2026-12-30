`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: lcd_driver
// Description: 16 x 2 텍스트 LCD에 16 글자 두 줄을 쓴다,
//              50 MHz 시스템 클럭으로 동작
//
//   WEEK_8 ~ WEEK_10 LCD 예제와 같은 명령 흐름:
//     DELAY -> FUNCTION_SET -> DISP_ONOFF -> ENTRY_MODE   (리셋 후 한 번)
//     -> LINE1 -> LINE2 -> LINE1 -> LINE2 ...             (반복)
//   LINE1 / LINE2는 매 루프마다 16 글자를 전부 다시 쓰므로, 화면이
//   Clear Display 없이 line1 / line2를 따라간다 (깜빡임 없음).
//
//   이전 예제와의 차이:
//     예전에는 보드 클럭을 ~1 kHz로 낮추고 LCD_E = clk 였다.
//     여기는 클럭이 50 MHz (LCD에는 너무 빠름)라서, 카운터로 시간을
//     1 ms "슬롯"으로 나누고, 각 슬롯이 예전 1 kHz 클럭 한 번이
//     하던 일을 그대로 한다:
//
//       slot_cnt  0          SLOT/4            3*SLOT/4        SLOT-1
//                 |            |                   |              |
//       RS/RW/DB  X== 새 값, 슬롯 전체 동안 안정 ===================X
//       LCD_E     ____________|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|_______________
//                                                  ^ 여기서 LCD가 래치
//
//     데이터는 슬롯 시작에서 바뀌고, LCD_E는 0.25 ms 뒤에 high,
//     시작 후 0.75 ms에 low가 된다; LCD는 LCD_E의 하강 에지에서
//     RS/RW/DB를 받는다. LCD의 모든 타이밍 (setup, hold, 37 us
//     명령 시간)을 넉넉하게 만족한다. 화면 전체 갱신 한 번은
//     34 슬롯 = 34 ms. LCD_E는 쓰기 슬롯(RW = 0)에서만 펄스가 나온다.
//
//   글자: line1 / line2는 ASCII 코드 16개, 글자 0 (맨 왼쪽)이
//   비트 [127:120], 글자 15 (맨 오른쪽)가 비트 [7:0]. "Time : 12:00:00 "
//   같은 Verilog 문자열이 정확히 이 배치다.
//////////////////////////////////////////////////////////////////////////////////


// clk      : 시스템 클럭
// rst      : active-low 리셋
// line1    : 윗줄 16 글자
// line2    : 아랫줄 16 글자
// LCD_E    : enable, LCD는 하강 에지에서 RS/RW/DATA를 래치
// LCD_RS   : 레지스터 선택, 0 = 명령, 1 = 데이터 (글자)
// LCD_RW   : 0 = LCD에 쓰기, 1 = LCD에서 읽기
// LCD_DATA : DB[7:0], 명령 코드 또는 글자 코드
module lcd_driver(clk, rst, line1, line2, LCD_E, LCD_RS, LCD_RW, LCD_DATA);

parameter CLK_HZ = 50_000_000;  // 클럭 주파수

// 1 ms 슬롯 한 개의 클럭 수 (작은 CLK_HZ 시뮬레이션에서도 E 펄스가 생기도록 최소 4)
localparam SLOT = (CLK_HZ / 1000 >= 4) ? CLK_HZ / 1000 : 4;

input clk, rst;
input [127:0] line1, line2;
output reg LCD_E, LCD_RS, LCD_RW;
output reg [7:0] LCD_DATA;

// ------------------------------------------------------------------
// 1 ms 슬롯 타이밍
// ------------------------------------------------------------------
reg [31:0] slot_cnt;
wire slot_start = (slot_cnt == 0);      // 상태 / 데이터는 슬롯마다 한 번 갱신

always @(posedge clk or negedge rst)
begin
    if(!rst)
        slot_cnt <= 0;
    else if(slot_cnt >= SLOT - 1)
        slot_cnt <= 0;
    else
        slot_cnt <= slot_cnt + 1;
end

// LCD_E는 슬롯의 가운데 절반 동안 high, 쓰기 슬롯(RW = 0)에서만
//   DELAY 동안(그리고 리셋 직후) RW는 1이다. 그때 E가 high가 되면
//   LCD는 읽기 사이클을 하면서 DB[7:0]를 구동하고, FPGA도 LCD_DATA를
//   구동하므로 -> 양쪽이 같은 선을 구동하게 된다. E를 low로 잡아두면
//   LCD는 버스를 절대 구동하지 않는다. LCD_RW는 슬롯 시작에서 바뀌므로
//   SLOT/4 클럭 뒤 E 구간이 열릴 때는 이미 안정되어 있다.
always @(posedge clk or negedge rst)
begin
    if(!rst)
        LCD_E <= 1'b0;
    else
        LCD_E <= (slot_cnt >= SLOT / 4) && (slot_cnt < SLOT * 3 / 4) && !LCD_RW;
end

// ------------------------------------------------------------------
// 명령 상태 머신 (LCD 명령 하나당 상태 하나)
// ------------------------------------------------------------------
reg [2:0] state;
localparam DELAY        = 3'd0,     // LCD 전원 투입 리셋 대기
           FUNCTION_SET = 3'd1,     // 데이터 길이 / 줄 수
           DISP_ONOFF   = 3'd2,     // 화면, 커서, 깜빡임 켜기/끄기
           ENTRY_MODE   = 3'd3,     // 커서 이동 방향 / 화면 시프트
           LINE1        = 3'd4,     // 1행 쓰기 (주소 0x00~0x0F)
           LINE2        = 3'd5;     // 2행 쓰기 (주소 0x40~0x4F)

// 각 상태의 cnt 한계값: 상태는 (한계값 + 1) 슬롯 동안 지속
// LINE1 / LINE2: cnt 0 = 주소 설정, cnt 1~16 = 글자 0~15
localparam DELAY_CNT        = 70,
           FUNCTION_SET_CNT = 30,
           DISP_ONOFF_CNT   = 30,
           ENTRY_MODE_CNT   = 30,
           LINE_CNT         = 16;

reg [7:0] cnt;      // 현재 상태 안의 슬롯 카운터

reg [7:0] cnt_limit;
always @(*)
begin
    case(state)
        DELAY        : cnt_limit = DELAY_CNT;
        FUNCTION_SET : cnt_limit = FUNCTION_SET_CNT;
        DISP_ONOFF   : cnt_limit = DISP_ONOFF_CNT;
        ENTRY_MODE   : cnt_limit = ENTRY_MODE_CNT;
        default      : cnt_limit = LINE_CNT;            // LINE1, LINE2
    endcase
end

// 상태 전이 + cnt, 슬롯마다 한 번
always @(posedge clk or negedge rst)
begin
    if(!rst) begin
        state <= DELAY;
        cnt   <= 0;
    end
    else if(slot_start) begin
        if(cnt >= cnt_limit) begin
            cnt <= 0;
            case(state)
                DELAY        : state <= FUNCTION_SET;
                FUNCTION_SET : state <= DISP_ONOFF;
                DISP_ONOFF   : state <= ENTRY_MODE;
                ENTRY_MODE   : state <= LINE1;
                LINE1        : state <= LINE2;
                LINE2        : state <= LINE1;      // LINE1로 돌아감, 초기화 상태는 건너뜀
                default      : state <= DELAY;
            endcase
        end
        else
            cnt <= cnt + 1;
    end
end

// 16 글자 줄의 c번째 글자 (0 = 맨 왼쪽)
function [7:0] char_at;
input [127:0] line;
input [3:0]   c;
begin
    char_at = line[127 - 8*c -: 8];
end
endfunction

// ------------------------------------------------------------------
// 명령 / 데이터 출력, 슬롯마다 한 번
// {LCD_RS, LCD_RW, LCD_DATA} = {RS, RW, DB[7:0]}
//   RS = 0, RW = 0 : 명령 쓰기
//   RS = 1, RW = 0 : DD-RAM에 데이터 (글자 코드) 쓰기
// ------------------------------------------------------------------
always @(posedge clk or negedge rst)
begin
    if(!rst)
        {LCD_RS, LCD_RW, LCD_DATA} <= 10'b1_1_0000_0000;    // RW = 1: 아무것도 안 씀 (LCD_E는 low 유지)
    else if(slot_start) begin
        case(state)
            FUNCTION_SET :
                {LCD_RS, LCD_RW, LCD_DATA} <= 10'b0_0_0011_1000;
                // DB = 0 0 1 DL N F x x
                // DL = 1 => 8 비트 데이터, N = 1 => 2 줄, F = 0 => 5 x 8 도트
            DISP_ONOFF :
                {LCD_RS, LCD_RW, LCD_DATA} <= 10'b0_0_0000_1100;
                // DB = 0 0 0 0 1 D C B
                // D = 1 => 화면 켬, C = 0 => 커서 끔, B = 0 => 깜빡임 끔
            ENTRY_MODE :
                {LCD_RS, LCD_RW, LCD_DATA} <= 10'b0_0_0000_0110;
                // DB = 0 0 0 0 0 1 I/D S
                // I/D = 1 => 쓸 때마다 주소 +1, S = 0 => 화면 시프트 없음
            LINE1 :
                if(cnt == 0)
                    {LCD_RS, LCD_RW, LCD_DATA} <= 10'b0_0_1000_0000;            // DD-RAM 주소 0x00 설정
                else
                    {LCD_RS, LCD_RW, LCD_DATA} <= {2'b10, char_at(line1, cnt - 1)}; // 글자 cnt-1 (주소 자동 +1)
            LINE2 :
                if(cnt == 0)
                    {LCD_RS, LCD_RW, LCD_DATA} <= 10'b0_0_1100_0000;            // DD-RAM 주소 0x40 설정
                else
                    {LCD_RS, LCD_RW, LCD_DATA} <= {2'b10, char_at(line2, cnt - 1)};
            default :
                {LCD_RS, LCD_RW, LCD_DATA} <= 10'b1_1_0000_0000;
                // DELAY 상태: RW = 1이고 LCD_E는 low 유지, 전원 투입 대기 동안 아무 일도 없음
        endcase
    end
end

endmodule
