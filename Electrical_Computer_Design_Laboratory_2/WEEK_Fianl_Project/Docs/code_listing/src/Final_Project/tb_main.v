`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: tb_main
// Description: main의 테스트벤치 (신호등 제어기: 주간/야간 순서,
//              LCD, 긴급 모드)
//
//   여기서는 CLK_HZ를 1000으로 두므로, 설계상 "실제 1 초"가 겨우
//   1000 클럭 (시뮬레이션 시간 10 us)이다. 아래에 출력되는 시간은 모두
//   이 설계상 초 단위이며, 리셋 해제부터 센다.
//
//   시작 시각 07:59:40 (야간), 배속 x1. 시나리오:
//      0 s : 야간 순서가 B부터 시작
//     20 s : 시계가 08:00:00 도달 -> 실행 중인 상태가 끝난 뒤 주간 순서 (A)
//     36 s : 긴급 버튼 (접점 바운스 포함) -> 황색 1 초, A 15 초,
//            황색 1 초, 중단됐던 상태 F 다시
//     45 s : 긴급 중에 긴급 버튼 다시 누름 (무시되어야 함)
//     85 s : +1 시간 x 15 (바운스 포함) -> 23:xx -> B부터 야간 순서
//    170 s : 몇 초 동안 배속 x10 / x100 / x200 -> 시계가 빨라짐
//
//   출력:
//     램프가 바뀔 때마다 한 줄 : 시간, phase, 문자, 램프, LCD 문자열
//     "LCD |...|"              : LCD_E/RS/RW/DATA에 연결한 HD44780 모델이
//                                실제로 보여주는 내용
//////////////////////////////////////////////////////////////////////////////////

module tb_main;

localparam CLK_HZ = 1000;           // 설계상 1 초당 클럭 수
localparam T      = 10;             // 클럭 주기 [ns]
localparam real SEC = T * CLK_HZ;   // 설계상 1 초당 ns

reg clk = 1'b0;
reg rst = 1'b0;
reg [1:0] scale_sel = 2'd0;
reg btn_hour = 1'b0;
reg btn_emg  = 1'b0;

wire LCD_E, LCD_RS, LCD_RW;
wire [7:0] LCD_DATA;
wire [23:0] state;

main #(.CLK_HZ(CLK_HZ), .INIT_HOUR(7), .INIT_MIN(59), .INIT_SEC(40)) dut(
    .clk(clk), .rst(rst), .scale_sel(scale_sel), .btn_hour(btn_hour), .btn_emg(btn_emg),
    .LCD_E(LCD_E), .LCD_RS(LCD_RS), .LCD_RW(LCD_RW), .LCD_DATA(LCD_DATA), .state(state));

always #(T/2) clk = ~clk;

real t0 = 0.0;                      // 리셋 해제 시점의 시뮬레이션 시간

// ------------------------------------------------------------------
// 출력용 램프 해석
// ------------------------------------------------------------------
// 차량 4비트 {R, Y, G, L} -> "RYGL", '.' = 꺼짐
function [31:0] veh_str;
input [3:0] v;
begin
    veh_str = { (v[3] ? "R" : "."), (v[2] ? "Y" : "."), (v[1] ? "G" : "."), (v[0] ? "L" : ".") };
end
endfunction

// 보행자 2비트 {R, G} -> R / G / . (둘 다 꺼짐 = 점멸 꺼짐) / ? (둘 다 켜짐: 오류)
function [7:0] ped_chr;
input [1:0] p;
begin
    case(p)
        2'b10   : ped_chr = "R";
        2'b01   : ped_chr = "G";
        2'b00   : ped_chr = ".";
        default : ped_chr = "?";
    endcase
end
endfunction

function [39:0] phase_name;
input [2:0] p;
begin
    case(p)
        3'd0    : phase_name = "START";
        3'd1    : phase_name = "RUN  ";
        3'd2    : phase_name = "YEL  ";
        3'd3    : phase_name = "EMG_Y";
        3'd4    : phase_name = "EMG  ";
        3'd5    : phase_name = "RET_Y";
        default : phase_name = "?????";
    endcase
end
endfunction

always @(state)
begin
    if(rst)
        $display("%8.3f s  %s %s | E:%s W:%s S:%s N:%s | walk E:%s W:%s S:%s N:%s | %s| %s|",
                 ($realtime - t0) / SEC,
                 phase_name(dut.TC.FSM.phase), "A" + dut.TC.FSM.cur_letter,
                 veh_str(state[23:20]), veh_str(state[19:16]), veh_str(state[15:12]), veh_str(state[11:8]),
                 ped_chr(state[7:6]), ped_chr(state[5:4]), ped_chr(state[3:2]), ped_chr(state[1:0]),
                 dut.line1, dut.line2);
end

// ------------------------------------------------------------------
// HD44780 모델: LCD_E의 하강 에지에서 DD-RAM에 씀
// ------------------------------------------------------------------
reg [7:0] ddram [0:127];
reg [6:0] addr = 0;
integer k;
initial for(k = 0; k < 128; k = k + 1) ddram[k] = "~";    // '~' = 한 번도 안 써짐

always @(negedge LCD_E)
begin
    if(!LCD_RW) begin
        if(!LCD_RS) begin
            if(LCD_DATA[7]) addr <= LCD_DATA[6:0];          // DD-RAM 주소 설정
        end
        else begin
            ddram[addr] <= LCD_DATA;                        // 글자 쓰기
            addr <= addr + 1;                               // entry mode: +1
        end
    end
end

task show_lcd;
reg [127:0] l1, l2;
integer c;
begin
    for(c = 0; c < 16; c = c + 1) begin
        l1[127 - 8*c -: 8] = ddram[c];
        l2[127 - 8*c -: 8] = ddram[64 + c];
    end
    $display("%8.3f s  LCD |%s|", ($realtime - t0) / SEC, l1);
    $display("            LCD |%s|", l2);
end
endtask

// ------------------------------------------------------------------
// 접점 바운스가 있는 버튼 누름 (여기서 디바운스 시간 = 10 클럭)
// ------------------------------------------------------------------
task press_hour;
begin
    btn_hour = 1; #(T*2);  btn_hour = 0; #(T*3);    // 바운스
    btn_hour = 1; #(T*1);  btn_hour = 0; #(T*2);    // 바운스
    btn_hour = 1; #(T*60);                          // 누르고 있음
    btn_hour = 0; #(T*3);  btn_hour = 1; #(T*2);    // 뗄 때 바운스
    btn_hour = 0; #(T*60);
end
endtask

task press_emg;
begin
    btn_emg = 1; #(T*2);  btn_emg = 0; #(T*3);
    btn_emg = 1; #(T*1);  btn_emg = 0; #(T*2);
    btn_emg = 1; #(T*60);
    btn_emg = 0; #(T*3);  btn_emg = 1; #(T*2);
    btn_emg = 0; #(T*60);
end
endtask

// 디바운스 + oneshot 뒤의 한 클럭 펄스 개수를 셈
integer n_hour_inc = 0, n_emg_btn = 0;
always @(posedge clk)
begin
    if(dut.hour_inc) n_hour_inc = n_hour_inc + 1;
    if(dut.emg_btn)  n_emg_btn  = n_emg_btn + 1;
end

task wait_until;    // 설계상 s 초까지 기다림
input real s;
begin
    #((t0 + s * SEC) - $realtime);
end
endtask

// ------------------------------------------------------------------
// 시나리오
// ------------------------------------------------------------------
integer p;
initial
begin
    #(T*10.5);
    rst = 1;
    t0 = $realtime;
    $display("---- reset released, 07:59:40, scale x1 ----");

    wait_until(2.0);    show_lcd;
    wait_until(23.0);   show_lcd;

    wait_until(36.0);
    $display("---- %0.3f s: emergency button ----", ($realtime - t0) / SEC);
    press_emg;
    wait_until(38.0);   show_lcd;
    wait_until(45.0);
    $display("---- %0.3f s: emergency button again (ignored) ----", ($realtime - t0) / SEC);
    press_emg;
    wait_until(54.0);   show_lcd;

    wait_until(85.0);
    $display("---- %0.3f s: +1 hour x 15 ----", ($realtime - t0) / SEC);
    for(p = 0; p < 15; p = p + 1) press_hour;
    $display("---- %0.3f s: presses done, clock %s ----", ($realtime - t0) / SEC, dut.line1);
    wait_until(90.0);   show_lcd;

    wait_until(170.0);
    $display("---- %0.3f s: clock %s, scale x10 for 2 s ----", ($realtime - t0) / SEC, dut.line1);
    scale_sel = 2'd1;
    wait_until(172.0);
    $display("---- %0.3f s: clock %s, scale x100 for 2 s ----", ($realtime - t0) / SEC, dut.line1);
    scale_sel = 2'd2;
    wait_until(174.0);
    $display("---- %0.3f s: clock %s, scale x200 ----", ($realtime - t0) / SEC, dut.line1);
    scale_sel = 2'd3;
    wait_until(176.0);
    $display("---- %0.3f s: clock %s ----", ($realtime - t0) / SEC, dut.line1);

    // 시계가 08:00을 지날 때까지 x200 (약 23:2x -> 08:00 = ~8.6 시간 = ~155 초)
    wait_until(345.0);
    show_lcd;
    $display("---- end: hour_inc pulses = %0d (expect 15), emg_btn pulses = %0d (expect 2, 2nd ignored) ----",
             n_hour_inc, n_emg_btn);
    $finish;
end

endmodule
