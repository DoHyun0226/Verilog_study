`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2026/12/07 23:28:42
// Design Name: 
// Module Name: tb_btn_debounce
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module tb_btn_debounce;

localparam CLK_HZ = 1000;
localparam DEBOUNCE_MS = 5;
localparam T = 10;

reg clk = 0, rst = 0, btn = 0;
wire btn_db;


btn_debounce #(.CLK_HZ(CLK_HZ), .DEBOUNCE_MS(DEBOUNCE_MS)) D1(.clk(clk), .rst(rst), .btn(btn), .btn_db(btn_db));


always #(T/2) clk = ~clk;


task push_btn_n_clk;
input integer n_clk;
begin
    btn = 1'b1;
    #(n_clk*T)
    $strobe("push_btn_n_clk(%0d)", n_clk);
    $strobe("time = %5t   /   btn_s1 = %b   /   btn_s2 = %b   /   btn_db = %b", $time, D1.btn_s1, D1.btn_s2, btn_db);
    btn = 0;
end
endtask

initial
begin
    #(T) rst = 1'b1;
    #(5*T)
    
    push_btn_n_clk(4);
    
    #(5*T)
    
    push_btn_n_clk(15);
    
    #(5*T)
    
    push_btn_n_clk(5);
    
    #(5*T)
    $finish;
end


endmodule
