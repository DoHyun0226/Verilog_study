`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 2026/11/17 15:09:34
// Design Name:
// Module Name: oneshot_trigger
// Project Name:
// Target Devices:
// Tool Versions:
// Description:
//
// Dependencies:
//
// Revision:
// Revision 0.01 - 파일 생성
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////


// clk      : 시스템 클럭
// rst      : active-low 리셋
// btn      : 버튼 입력
// btn_trig : btn의 상승 에지마다 한 클럭 펄스
module oneshot_universal(clk, rst, btn, btn_trig);

parameter WIDTH = 1;
input clk, rst;
input [WIDTH-1:0] btn;
reg [WIDTH-1:0] btn_reg;    // 한 클럭 지연된 btn
output reg [WIDTH-1:0] btn_trig;

always @(negedge rst or posedge clk) begin
    if(!rst) begin
        btn_reg <= {WIDTH{1'b0}};
        btn_trig <= {WIDTH{1'b0}};
    end
    else begin
        btn_reg <= btn;
        btn_trig <= btn & ~btn_reg;     // 지금은 high, 한 클럭 전에는 low
    end
end
endmodule
