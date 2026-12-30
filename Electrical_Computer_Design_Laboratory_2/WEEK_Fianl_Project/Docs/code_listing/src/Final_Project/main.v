`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 2026/11/17 14:07:05
// Design Name:
// Module Name: main
// Project Name: 기말 프로젝트 - 4방향 신호등 제어기
// Target Devices: xc7s75fgga484-1 (Combo II-DLD + 신호등 모듈)
// Tool Versions: Vivado 2025.2.1
// Description: 최상위 모듈
//
// Dependencies: btn_debounce.v, oneshot_trigger.v, time_keeper.v,
//               traffic_ctrl.v, lamp_pattern.v, lcd_driver.v
//               제약 파일: common.xdc + test_main.xdc
//
// Revision:
// Revision 0.01 - 파일 생성
// Revision 0.02 - TEST_MAIN 빌드 (주간/야간 순서, LCD, 긴급 모드)
// Revision 0.03 - TEST_LAMP_BTN 빌드를 별도 프로젝트로 분리
//                 (WEEK_Fianl_Project/Final_Project_Test_Lamp_Button),
//                 그래서 `define 빌드 스위치는 없어짐
// Additional Comments:
//
//   ===== 보드 조작 ============================================================
//     SW1        : 리셋, active low (SW1 off -> 리셋: 램프 꺼짐, 시각 = 00:00:00)
//     SW3 SW2    : 시계 배속  00 = x1, 01 = x10, 10 = x100, 11 = x200
//     SM_1       : +1 시간
//     SM_2       : 긴급 차량 (남 -> 북)
//
//   ===== 동작 =================================================================
//     주간 (08:00 ~ 23:00) : A -> D -> F -> E -> G -> E   각 5 초
//     야간 (23:00 ~ 08:00) : B -> A -> C -> A -> E -> H   각 10 초
//     - 두 상태 사이에 1 초 황색 (5 / 10 초 뒤에 붙음)
//     - 다음 상태에서 적색이 되는 보행자 녹색등은 후반부에 점멸
//     - 주간 / 야간은 한 상태가 끝날 때 확인; 바뀌었으면 다른 순서를
//       첫 상태부터 시작
//     - 긴급 버튼: 1 초 (황색) 뒤 상태 A 15 초, 황색 1 초,
//       그다음 실행 중이던 상태를 처음 시간부터 다시 시작
//     - 배속 (x1 / x10 / x100 / x200)은 시계와 모든 신호 시간
//       (상태, 황색, 점멸, 긴급)을 같은 비율로 바꾼다
//
//     LCD 1행 : "Time : 11:48:32 "
//     LCD 2행 : "State: A (night)"    평상시
//               "EMG  : A (night)"    긴급 모드
//               (한 줄이 16 글자라서, 실험 예시의 "State : A (night)"는
//                ':' 앞의 공백을 빼고 씀)
//               (day) / (night)는 시계를 따른다.
//
//   ===== 블록도 ===============================================================
//
//     btn_hour -> btn_debounce -+-> oneshot -+-> hour_inc -> time_keeper --> hour, min, sec -+
//     btn_emg  -> btn_debounce -+            |                ^    |                        |
//     scale_sel (SW3 SW2) -> 2-FF sync ------|----------------+    | is_day                 |
//                                            |                     v                        |
//                                            +-> emg_btn ----> traffic_ctrl --> state[23:0] (24 lamps)
//                                                                  |                        |
//                                                 disp_letter, emg_active                   |
//                                                                  v                        v
//                                                            line2 text               line1 text
//                                                                  +--> lcd_driver <--------+
//                                                                           |
//                                                              LCD_E, LCD_RS, LCD_RW, LCD_DATA
//
//     동기화된 배속 값(scale_s2)은 time_keeper와 traffic_ctrl 둘 다로 간다.
//
//////////////////////////////////////////////////////////////////////////////////


module main(
    input clk,
    input rst,
    input [1:0] scale_sel,          // SW3 SW2: 0 = x1, 1 = x10, 2 = x100, 3 = x200
    input btn_hour,                 // SM_1: +1 시간
    input btn_emg,                  // SM_2: 긴급 차량
    output LCD_E,                   // 텍스트 LCD enable
    output LCD_RS,                  // 텍스트 LCD 레지스터 선택
    output LCD_RW,                  // 텍스트 LCD 읽기 / 쓰기
    output [7:0] LCD_DATA,          // 텍스트 LCD DB[7:0]
    output [23:0] state             // 램프 24개, traffic_ctrl이 구동; 비트 배치: lamp_pattern.v 참고
);
    // ------------------------------------------------------------------
    // 설정값 (테스트벤치가 덮어씀: main #(.CLK_HZ(1000), ...))
    //   보드는 아래 기본값을 쓰고, tb_main만 바꾼다:
    //     main #(.CLK_HZ(1000), .INIT_HOUR(7), .INIT_MIN(59), .INIT_SEC(40))
    //
    //   CLK_HZ : 클럭 주파수. 시간을 세는 모든 모듈에 전달되고,
    //            각 모듈은 이 값으로 실제 시간을 클럭 수로 바꾼다:
    //              btn_debounce : 10 ms 디바운스        ->     500_000 클럭
    //              time_keeper  : 시계 1 초 / 배속      -> 50_000_000 ~ 250_000
    //              traffic_ctrl : 0.5 s 타이머 단위 / 배속 -> 25_000_000 ~ 125_000
    //              lcd_driver   : 1 ms LCD 슬롯         ->      50_000 클럭
    //              (50 MHz 기준 숫자)
    //            시뮬레이션에서 50 MHz는 1 초에 5천만 클럭이 필요해서,
    //            몇 분짜리 신호등 주기를 돌리기엔 너무 느리다.
    //            CLK_HZ = 1000이면 설계상 1 초가 1000 클럭: 모든 시간이
    //            같은 비율로 줄어들므로 동작은 같고 시뮬레이션은
    //            50_000 배 빨라진다. (그래서 하위 모듈들은 카운터 한계값에
    //            최솟값을 둔다, 예: "(CLK_HZ / 1000 >= 4) ? ... : 4":
    //            작은 CLK_HZ 때문에 한계값이 0이 되면 안 되기 때문)
    //
    //   INIT_HOUR / INIT_MIN / INIT_SEC : 리셋 후 time_keeper 값.
    //            보드: SW1 리셋 후 00:00:00 (야간).
    //            테스트벤치: 07:59:40, 그래서 08:00의 야간 -> 주간 전환이
    //            8 시간(28_800 초)이 아니라 20 초 뒤에 온다.
    //
    //   모듈 선언 줄의 #( ) 목록이 아니라 여기서 선언함: #( ) 목록이
    //   있으면 Verilog는 아래 parameter를 전부 localparam으로 취급한다.
    // ------------------------------------------------------------------
    parameter CLK_HZ    = 50_000_000;   // B6 클럭 주파수 [Hz]
    parameter INIT_HOUR = 0;            // 리셋 후 시계 값
    parameter INIT_MIN  = 0;
    parameter INIT_SEC  = 0;

    // ---- DIP 스위치: 2-FF 동기화기 -----------------------------------
    // 스위치는 clk와 무관하다. 플립플롭 두 개를 거쳐서 time_keeper와
    // traffic_ctrl이 깨끗한 값을 보게 한다 (스위치는 아무 때나 바뀔 수 있음).
    //
    //   필요한 이유:
    //     1. 메타안정성: 스위치가 clk 에지 바로 그때 바뀌면 플립플롭의
    //        setup / hold 시간이 깨져서 출력이 잠깐 0과 1 사이에 머물 수 있다.
    //     2. 같은 클럭에 서로 다른 값: time_keeper에서 scale_sel은
    //        논리(pre_limit -> sec_tick)를 거쳐 여러 레지스터(pre_cnt, sec)로
    //        간다. 동기화 안 된 스위치면 경로 지연 때문에 같은 클럭에
    //        pre_cnt는 sec_tick = 1, sec는 0을 볼 수 있다
    //        -> pre_cnt는 다시 시작하는데 sec는 안 셈 (1 초 손실).
    //        scale_s2는 clk 에지에서만 바뀌므로 모든 논리가 한 값을 본다.
    //
    //   두 단의 동작:
    //     scale_s1 : 메타안정 상태가 될 수 있다. 매우 빠르게 (시간에 대해
    //                지수적으로) 0 또는 1로 안정된다.
    //     scale_s2 : 한 클럭(20 ns) 뒤의 scale_s1을 받는다; 그때쯤이면
    //                scale_s1은 거의 확실히 안정되었으므로 scale_s2는 깨끗한 값을 받는다.
    //                scale_s2도 메타안정이 될 가능성이 없진 않지만
    //                (20 ns 뒤에도 scale_s1이 안정 안 됨), 그 확률이 매우 작아서
    //                MTBF가 보드 수명보다 훨씬 길다.
    //                여유가 더 필요하면 3단을 쓴다.
    //
    //   안정된 값이 항상 새 값인 것은 아니다: 메타안정 scale_s1이 옛 값으로
    //   안정될 수도 있고, 그러면 새 값은 한 클럭 뒤에 온다. 동기화기는
    //   정확한 순간을 약속하지 않는다; 1 ~ 2 클럭 늦을 수 있지만
    //   깨끗한 0 / 1을 약속한다.
    //
    //   두 비트는 따로 동기화되므로, 두 비트가 동시에 바뀌면 (01 -> 10)
    //   한 클럭 동안 00이나 11이 보일 수 있다. 어떤 값이든 유효한 배속이고
    //   20 ns만 지속되므로 여기서는 문제가 없다.
    reg [1:0] scale_s1, scale_s2;
    always @(posedge clk or negedge rst)
    begin
        if(!rst) begin
            scale_s1 <= 2'b00;
            scale_s2 <= 2'b00;
        end
        else begin
            scale_s1 <= scale_sel;
            scale_s2 <= scale_s1;
        end
    end

    // ---- 버튼: 디바운스 -> 누를 때마다 한 클럭 펄스 ------------------
    //   btn_debounce : 50 MHz에서는 접점의 떨림이 다 보이므로,
    //                  10 ms 동안 변화가 없어야 레벨을 받아들인다
    //   oneshot      : 누르는 순간(레벨의 상승 에지)에 1 클럭 펄스
    wire hour_db, emg_db;       // 깨끗한 버튼 레벨
    btn_debounce #(.CLK_HZ(CLK_HZ)) DB_HOUR(.clk(clk), .rst(rst), .btn(btn_hour), .btn_db(hour_db));
    btn_debounce #(.CLK_HZ(CLK_HZ)) DB_EMG (.clk(clk), .rst(rst), .btn(btn_emg),  .btn_db(emg_db));

    wire [1:0] main_trig;       // [1] = +1 시간, [0] = 긴급
    oneshot_universal #(.WIDTH(2)) O_MAIN(.clk(clk), .rst(rst), .btn({hour_db, emg_db}), .btn_trig(main_trig));

    wire hour_inc = main_trig[1];
    wire emg_btn  = main_trig[0];

    // ---- 신호등 시각 (hh:mm:ss) --------------------------------------
    wire [4:0] hour;
    wire [5:0] min, sec;
    wire       is_day;          // 1 = 08:00 ~ 23:00
    time_keeper #(.CLK_HZ(CLK_HZ), .INIT_HOUR(INIT_HOUR), .INIT_MIN(INIT_MIN), .INIT_SEC(INIT_SEC))
        TK(.clk(clk), .rst(rst), .scale_sel(scale_s2), .hour_inc(hour_inc),
           .hour(hour), .min(min), .sec(sec), .is_day(is_day));

    // ---- 신호등 ------------------------------------------------------
    wire [2:0] disp_letter;     // LCD에 표시할 상태, 0 = A ... 7 = H
    wire       emg_active;      // 1 = 긴급 모드
    traffic_ctrl #(.CLK_HZ(CLK_HZ))
        TC(.clk(clk), .rst(rst), .scale_sel(scale_s2), .is_day(is_day), .emg_btn(emg_btn),
           .lamp(state), .disp_letter(disp_letter), .emg_active(emg_active));

    // ---- LCD 문자열 --------------------------------------------------
    // 10진 숫자 0 ~ 9의 ASCII 코드: '0' = 0x30
    function [7:0] dec_ascii;
    input [3:0] d;
    begin
        dec_ascii = 8'h30 + d;
    end
    endfunction

    // 1행 : "Time : hh:mm:ss "   (7 + 8 + 1 = 16 글자)
    wire [127:0] line1 = { "Time : ",
                           dec_ascii(hour / 10), dec_ascii(hour % 10), ":",
                           dec_ascii(min  / 10), dec_ascii(min  % 10), ":",
                           dec_ascii(sec  / 10), dec_ascii(sec  % 10), " " };

    // 2행 : "State: A (night)"   (5 + 2 + 1 + 1 + 7 = 16 글자)
    //       "EMG  : A (day)  "   긴급 모드일 때
    wire [7:0] letter_ascii = 8'h41 + disp_letter;     // 'A' = 0x41, 'B' = 0x42, ...
    wire [127:0] line2 = { (emg_active ? "EMG  " : "State"),
                           ": ",
                           letter_ascii,
                           " ",
                           (is_day ? "(day)  " : "(night)") };

    lcd_driver #(.CLK_HZ(CLK_HZ))
        LCD(.clk(clk), .rst(rst), .line1(line1), .line2(line2),
            .LCD_E(LCD_E), .LCD_RS(LCD_RS), .LCD_RW(LCD_RW), .LCD_DATA(LCD_DATA));
endmodule
