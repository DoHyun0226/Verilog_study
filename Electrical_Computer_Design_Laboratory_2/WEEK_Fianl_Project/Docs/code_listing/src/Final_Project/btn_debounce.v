`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: btn_debounce
// Description: 푸시 버튼의 접점 떨림(바운스)을 없앤다
//
//   여기서 필요한 이유:
//     앞선 실험들에서는 클럭이 ~1 kHz라서 한 클럭(1 ms)이 이미 대부분의
//     바운스보다 길었다. 이 프로젝트는 50 MHz로 돌아서 한 번 누를 때
//     수천 클럭 동안 떨린다. 이 모듈이 없으면 "+1 시간"을 한 번 눌러도
//     여러 시간이 더해질 수 있다.
//
//   동작:
//     1. btn을 플립플롭 두 개(btn_s1 -> btn_s2)에 통과시켜
//        비동기 버튼을 clk에 동기화한다.
//     2. btn_s2가 받아들인 레벨 btn_db와 다른 동안 cnt가 증가한다.
//        다시 같아지면(바운스) cnt는 0으로 돌아간다.
//     3. btn_s2가 STABLE_CYC 클럭(= DEBOUNCE_MS ms) 연속으로 다를 때만
//        btn_db가 새 레벨을 받는다.
//
//     btn     _____|‾|_|‾‾|_|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|_|‾|________
//     btn_db  ___________________________|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|__
//                          |<- 10 ms ->|
//
//   btn_db는 깨끗한 레벨이다. 누를 때마다 한 클럭 펄스를 얻으려면
//   뒤에 oneshot_universal을 붙인다.
//////////////////////////////////////////////////////////////////////////////////


// clk    : 시스템 클럭
// rst    : active-low 리셋
// btn    : 원래 버튼 입력 (1 = 눌림)
// btn_db : 디바운스된 버튼 레벨
module btn_debounce(clk, rst, btn, btn_db);

parameter CLK_HZ      = 50_000_000;     // 클럭 주파수(50MHz)
parameter DEBOUNCE_MS = 10;             // 입력이 이만큼 안정해야 함

// 입력이 안정되어 있어야 하는 클럭 수 (시뮬레이션의 작은 CLK_HZ에서도 최소 1)
// 50000000 * 0.001(1ms) * 10 = 500_000 클럭
localparam STABLE_CYC = (CLK_HZ / 1000 * DEBOUNCE_MS > 0) ? (CLK_HZ / 1000 * DEBOUNCE_MS) : 1;

input  clk, rst, btn;
output reg btn_db;

reg btn_s1, btn_s2;     // 2단 동기화기
reg [31:0] cnt;         // btn_s2가 btn_db와 다른 상태로 있던 시간, 최대: 4_294_967_295

always @(posedge clk or negedge rst)
begin
    if(!rst) begin
        btn_s1 <= 1'b0;
        btn_s2 <= 1'b0;
        btn_db <= 1'b0;
        cnt    <= 0;
    end
    else begin
        btn_s1 <= btn;
        btn_s2 <= btn_s1;

        if(btn_s2 == btn_db)
            cnt <= 0;                       // 받아들인 레벨과 같음 (또는 바운스): 다시 시작
        else if(cnt >= STABLE_CYC - 1) begin
            btn_db <= btn_s2;               // 충분히 오래 안정: 새 레벨을 받아들임
            cnt    <= 0;
        end
        else
            cnt <= cnt + 1;                 // 아직 다름: 계속 셈
    end
end

endmodule
