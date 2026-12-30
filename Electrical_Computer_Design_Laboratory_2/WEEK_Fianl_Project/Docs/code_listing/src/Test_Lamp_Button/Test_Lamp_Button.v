`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 2026/11/24 14:25:06
// Design Name:
// Module Name: Test_Lamp_Button
// Project Name: 기말 프로젝트 - 신호등 모듈 램프 테스트
// Target Devices: xc7s75fgga484-1 (Combo II-DLD + 신호등 모듈)
// Tool Versions: Vivado 2025.2.1
// Description: 램프 24개 보드 테스트, SM_1 ~ SM_8이 상태 A ~ H를 표시
//
// Dependencies: oneshot_trigger.v
//               제약 파일: common.xdc + test_lamp_btn.xdc
//
// Revision:
// Revision 0.01 - 파일 생성
// Revision 0.02 - Final_Project main.v의 TEST_LAMP_BTN 빌드에서 이곳으로 옮김
// Additional Comments:
//
//   SW1        : 리셋, active low (SW1 off -> 램프 전부 꺼짐)
//   SM_1 ~ SM_8: 실험 그림의 상태 A ~ H 표시
//                (안 누르거나 두 버튼을 동시에 누르면: 램프 유지)
//
//   아래 ST_A ~ ST_H 표는 Final_Project의 lamp_pattern.v와 같다.
//   2026-11-17에 보드에서 확인했다.
//   한쪽을 바꾸면 다른 쪽도 바꿀 것.
//
//////////////////////////////////////////////////////////////////////////////////


module Test_Lamp_Button(
    input clk,
    input rst,
    // btn[0]: 버튼 1 (SM_1) ... btn[7]: 버튼 8 (SM_8)
    input [7:0] btn,
    output reg [23:0] state         // 램프 24개, 1 = 켜짐
);
    // ------------------------------------------------------------------
    // 램프 패턴
    //   신호등 이름은 모듈 보드에 인쇄된 방위를 따른다
    //   (실험의 상태 그림과 같음: 북 = 그림의 위쪽).
    //   핀 표의 방향 이름은 다르다; common.xdc가 다시 연결한다.
    //
    //   차량 신호등 4비트    : {RED, YELLOW, GREEN, LEFT}
    //   보행자 신호등 2비트  : {RED, GREEN}  (횡단보도 양쪽 램프가 핀 한 쌍을 공유)
    //
    //   24비트 램프 벡터 배치 (차량이 상위, 보행자가 하위; 동 > 서 > 남 > 북):
    //     [23:20] 동 차량   [19:16] 서 차량
    //     [15:12] 남 차량   [11: 8] 북 차량
    //     [ 7: 6] 동 보행   [ 5: 4] 서 보행
    //     [ 3: 2] 남 보행   [ 1: 0] 북 보행
    // ------------------------------------------------------------------
    parameter  [3:0] V_R  = 4'b1000,    // 적색
                     V_Y  = 4'b0100,    // 황색
                     V_G  = 4'b0010,    // 녹색
                     V_L  = 4'b0001,    // 좌회전 화살표만
                     V_GL = 4'b0011;    // 녹색 + 좌회전 화살표

    parameter  [1:0] P_R  = 2'b10,      // 보행 적색
                     P_G  = 2'b01;      // 보행 녹색

    //                         E_veh W_veh S_veh N_veh  E_wk W_wk S_wk N_wk
    parameter  [23:0] ST_A = { V_R,  V_R,  V_G,  V_G,   P_G, P_G, P_R, P_R };
    parameter  [23:0] ST_B = { V_R,  V_R,  V_R,  V_GL,  P_G, P_R, P_R, P_R };
    parameter  [23:0] ST_C = { V_R,  V_R,  V_GL, V_R,   P_R, P_G, P_R, P_R };
    parameter  [23:0] ST_D = { V_R,  V_R,  V_L,  V_L,   P_R, P_R, P_R, P_R };
    parameter  [23:0] ST_E = { V_G,  V_G,  V_R,  V_R,   P_R, P_R, P_G, P_G };
    parameter  [23:0] ST_F = { V_R,  V_GL, V_R,  V_R,   P_R, P_R, P_R, P_G };
    parameter  [23:0] ST_G = { V_GL, V_R,  V_R,  V_R,   P_R, P_R, P_G, P_R };
    parameter  [23:0] ST_H = { V_L,  V_L,  V_R,  V_R,   P_R, P_R, P_R, P_R };
    parameter  [23:0] ST_default = 0;

    // ------------------------------------------------------------------
    // 버튼
    // ------------------------------------------------------------------
    parameter [7:0] btn_1 = 8'b00000001;
    parameter [7:0] btn_2 = 8'b00000010;
    parameter [7:0] btn_3 = 8'b00000100;
    parameter [7:0] btn_4 = 8'b00001000;
    parameter [7:0] btn_5 = 8'b00010000;
    parameter [7:0] btn_6 = 8'b00100000;
    parameter [7:0] btn_7 = 8'b01000000;
    parameter [7:0] btn_8 = 8'b10000000;

    wire [7:0] btn_trig;    // 누를 때마다 한 클럭 펄스
    oneshot_universal #(.WIDTH(8)) O_TEST_LAMP_BTN(.clk(clk), .rst(rst), .btn(btn), .btn_trig(btn_trig));

    always @(posedge clk, negedge rst)
    begin
        if(!rst)
            state <= ST_default;
        else
        begin
            case (btn_trig)
                btn_1: state <= ST_A;
                btn_2: state <= ST_B;
                btn_3: state <= ST_C;
                btn_4: state <= ST_D;
                btn_5: state <= ST_E;
                btn_6: state <= ST_F;
                btn_7: state <= ST_G;
                btn_8: state <= ST_H;
                default: state <= state;    // 안 누름 또는 여러 개 누름: 유지
            endcase
        end
    end
endmodule
