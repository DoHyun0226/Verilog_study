`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: lamp_pattern
// Description: 상태 문자 (A ~ H) -> 실험 그림의 24비트 램프 패턴
//
//   순수 조합 논리 조회표. traffic_ctrl은 이것을 두 개 쓴다:
//   하나는 지금 표시하는 상태("from"), 하나는 다음에 올 상태("to")용이고,
//   그래서 황색과 점멸 패턴을 만들 수 있다.
//
//   이 표는 WEEK_Fianl_Project/Final_Project_Test_Lamp_Button의
//   Test_Lamp_Button.v에 있는 ST_A ~ ST_H와 같고, 2026-11-17에 보드에서
//   확인했다. 한쪽을 바꾸면 다른 쪽도 바꿀 것.
//
//   신호등 이름은 모듈 보드에 인쇄된 방위를 따른다
//   (북 = 실험 그림의 위쪽). common.xdc가 이름을 핀에 연결한다.
//
//   24비트 램프 벡터 배치 (차량이 상위, 보행자가 하위; 동 > 서 > 남 > 북):
//     [23:20] 동 차량   [19:16] 서 차량
//     [15:12] 남 차량   [11: 8] 북 차량
//     [ 7: 6] 동 보행   [ 5: 4] 서 보행
//     [ 3: 2] 남 보행   [ 1: 0] 북 보행
//
//   차량 신호등 4비트   : {RED, YELLOW, GREEN, LEFT}
//   보행자 신호등 2비트 : {RED, GREEN}
//////////////////////////////////////////////////////////////////////////////////


// letter : 0 = A, 1 = B, ... 7 = H
// lamp   : 램프 24개, 1 = 켜짐
module lamp_pattern(letter, lamp);

input  [2:0]  letter;
output reg [23:0] lamp;

// 차량 신호등 4비트 {RED, YELLOW, GREEN, LEFT}
localparam [3:0] V_R  = 4'b1000,    // 적색
                 V_G  = 4'b0010,    // 녹색 (직진)
                 V_L  = 4'b0001,    // 좌회전 화살표만
                 V_GL = 4'b0011;    // 녹색 + 좌회전 화살표

// 보행자 신호등 2비트 {RED, GREEN}
localparam [1:0] P_R  = 2'b10,      // 보행 적색
                 P_G  = 2'b01;      // 보행 녹색

always @(*)
begin
    case(letter)
        //                      E_veh W_veh S_veh N_veh  E_wk W_wk S_wk N_wk
        3'd0 : lamp = { V_R,  V_R,  V_G,  V_G,   P_G, P_G, P_R, P_R };   // A: 남북 직진, 동서 보행
        3'd1 : lamp = { V_R,  V_R,  V_R,  V_GL,  P_G, P_R, P_R, P_R };   // B: 북 직진 + 좌회전
        3'd2 : lamp = { V_R,  V_R,  V_GL, V_R,   P_R, P_G, P_R, P_R };   // C: 남 직진 + 좌회전
        3'd3 : lamp = { V_R,  V_R,  V_L,  V_L,   P_R, P_R, P_R, P_R };   // D: 남북 좌회전
        3'd4 : lamp = { V_G,  V_G,  V_R,  V_R,   P_R, P_R, P_G, P_G };   // E: 동서 직진, 남북 보행
        3'd5 : lamp = { V_R,  V_GL, V_R,  V_R,   P_R, P_R, P_R, P_G };   // F: 서 직진 + 좌회전
        3'd6 : lamp = { V_GL, V_R,  V_R,  V_R,   P_R, P_R, P_G, P_R };   // G: 동 직진 + 좌회전
        default : lamp = { V_L,  V_L,  V_R,  V_R,   P_R, P_R, P_R, P_R }; // H: 동서 좌회전
    endcase
end

endmodule
