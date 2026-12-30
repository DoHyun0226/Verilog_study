`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: traffic_fsm
// Description: 신호등의 phase FSM과 순서 내 위치
//              (traffic_ctrl의 일부; 타이밍은 traffic_timer에서 옴)
//
// ==============================================================================
//  1. 순서
// ==============================================================================
//   주간 (08:00 ~ 23:00) : A -> D -> F -> E -> G -> E -> (A ...)   각 5 초
//   야간 (23:00 ~ 08:00) : B -> A -> C -> A -> E -> H -> (B ...)   각 10 초
//
//   실행 중인 순서는 (seq_night, idx):
//     seq_night = 0 : 주간 순서,  1 : 야간 순서
//     idx       = 순서 내 위치, 0 ~ 5
//   seq_letter(seq_night, idx)가 상태 문자를 준다 (A = 0 ... H = 7).
//
//   주간 / 야간 전환: is_day (시계에서 옴)는 현재 상태(와 그 황색)가
//   끝날 때만 확인한다. 시계가 다른 시간대로 넘어갔으면 다음 상태는
//   다른 순서의 첫 상태다 (주간 -> 야간: B, 야간 -> 주간: A).
//   아니면 idx만 +1.
//
// ==============================================================================
//  2. Phase (FSM 레지스터 "phase")
// ==============================================================================
//
//      reset
//        |
//        v
//    P_START --(1 클럭: 시계로 주간/야간 순서 선택)---------------+
//                                                                 |
//        +--------------------------------------------------------+
//        v
//    +--------+  신호 시간 끝      +--------+  1 초 끝
//    | P_RUN  | -----------------> | P_YEL  | ---------> P_RUN (다음 상태)
//    | 5/10 s |                    |  1 s   |
//    +--------+                    +--------+
//        |  긴급 버튼                   |  긴급 버튼
//        +----------------+-------------+
//                         v
//                    +---------+  1 s   +-------+  15 s  +---------+  1 s
//                    | P_EMG_Y | -----> | P_EMG | -----> | P_RET_Y | ----> P_RUN
//                    |  1 s    |        |  A    |        |  1 s    |   (이전과 같은
//                    +---------+        +-------+        +---------+    상태, 타이머
//                    황색 -> A          상태 A           황색 복귀      재시작)
//
//   P_RUN   : 현재 상태를 표시. 다음 상태에서 적색이 되는 보행자 녹색등은
//             상태 시간의 후반부에 점멸한다.
//   P_YEL   : 두 상태 사이의 1 초 황색 (5 / 10 초 뒤에 붙음).
//   P_EMG_Y : 긴급 규칙의 "버튼 1 초 뒤"; 현재 상태에서 상태 A로 가는
//             황색이다.
//   P_EMG   : 긴급 차량 남 -> 북: 상태 A 15 초.
//   P_RET_Y : A에서 원래 상태로 돌아가는 1 초 황색.
//             긴급 동안 seq_night / idx는 건드리지 않으므로, P_RET_Y 뒤에
//             원래 상태가 새로운 5 / 10 초로 다시 실행된다.
//             시계(time_keeper)는 독립적이고 절대 멈추지 않는다.
//
//   버튼은 P_RUN과 P_YEL에서만 받아들인다. 긴급이 이미 진행 중일 때
//   다시 눌러도 아무 일도 없다.
//
//   Phase 길이 (0.5 s 단위): 주간 상태 10, 야간 상태 20,
//   황색 2, 긴급 A 30.
//
// ==============================================================================
//  3. 램프를 만드는 두 상태
// ==============================================================================
//   from_letter = 지금 표시하는 상태, to_letter = 다음에 올 상태:
//     P_RUN   : 현재            -> 다음 (점멸용, 시계로부터 실시간 계산)
//     P_YEL   : 현재            -> 다음 (P_RUN이 끝날 때 저장한 값)
//     P_EMG_Y : 현재            -> A
//     P_EMG   : A               -> 현재 (신호가 돌아갈 곳)
//     P_RET_Y : A               -> 현재
//////////////////////////////////////////////////////////////////////////////////


// clk        : 시스템 클럭
// rst        : active-low 리셋
// is_day     : 1 = 시계가 08:00 ~ 23:00 (time_keeper에서)
// emg_btn    : 한 클럭 펄스 = 긴급 버튼 눌림
// phase_done : 한 클럭 펄스 = 현재 phase 끝 (traffic_timer에서)
// phase_len  : 현재 phase의 길이, 0.5 s 단위 (traffic_timer로)
// timer_clr  : 1 = 타이머 재시작 (리셋 후 첫 클럭, 또는 긴급 수락;
//              타이머는 phase_done에서도 스스로 재시작함)
// from_letter: 지금 표시하는 상태 (0 = A ... 7 = H)
// to_letter  : 다음에 올 상태
// yellow     : 1 = 황색 phase (P_YEL, P_EMG_Y, P_RET_Y): from / to를 황색으로 섞음
// lamp_en    : 0 = 램프 전부 꺼짐 (P_START, 리셋 후 한 클럭)
// disp_letter: LCD용 상태 문자
// emg_active : 긴급 모드 (P_EMG_Y, P_EMG, P_RET_Y) 동안 1
module traffic_fsm(clk, rst, is_day, emg_btn, phase_done,
                   phase_len, timer_clr, from_letter, to_letter, yellow, lamp_en,
                   disp_letter, emg_active);

input clk, rst;
input is_day;           // time_keeper에서 (main -> traffic_ctrl -> 여기)
input emg_btn;          // main의 oneshot_universal O_MAIN에서 (-> traffic_ctrl -> 여기)
input phase_done;       // traffic_timer TMR에서
output reg [4:0] phase_len;
output timer_clr;
output reg [2:0] from_letter, to_letter;
output yellow;
output lamp_en;
output [2:0] disp_letter;
output emg_active;

// ------------------------------------------------------------------
// 상수
// ------------------------------------------------------------------
// phase 길이, 0.5 s 단위
localparam [4:0] DAY_STEPS   = 5'd10,   //  5 초
                 NIGHT_STEPS = 5'd20,   // 10 초
                 YEL_STEPS   = 5'd2,    //  1 초
                 EMG_STEPS   = 5'd30;   // 15 초

// phase
localparam [2:0] P_START = 3'd0,
                 P_RUN   = 3'd1,
                 P_YEL   = 3'd2,
                 P_EMG_Y = 3'd3,
                 P_EMG   = 3'd4,
                 P_RET_Y = 3'd5;

// 상태 문자
localparam [2:0] L_A = 3'd0, L_B = 3'd1, L_C = 3'd2, L_D = 3'd3,
                 L_E = 3'd4, L_F = 3'd5, L_G = 3'd6, L_H = 3'd7;

// ------------------------------------------------------------------
// 순서 표
// ------------------------------------------------------------------
// 주간 : idx 0~5 = A D F E G E
// 야간 : idx 0~5 = B A C A E H
function [2:0] seq_letter;
input       night;
input [2:0] i;
begin
    if(!night) // 주간
        case(i)
            3'd0 : seq_letter = L_A;
            3'd1 : seq_letter = L_D;
            3'd2 : seq_letter = L_F;
            3'd3 : seq_letter = L_E;
            3'd4 : seq_letter = L_G;
            default : seq_letter = L_E;
        endcase
    else
        case(i)
            3'd0 : seq_letter = L_B;
            3'd1 : seq_letter = L_A;
            3'd2 : seq_letter = L_C;
            3'd3 : seq_letter = L_A;
            3'd4 : seq_letter = L_E;
            default : seq_letter = L_H;
        endcase
end
endfunction

// ------------------------------------------------------------------
// 레지스터
// ------------------------------------------------------------------
reg [2:0]  phase;
reg        seq_night;   // 실행 중인 순서: 0 = 주간, 1 = 야간
reg [2:0]  idx;         // 실행 중인 순서 내 위치
reg        nxt_night;   // 다음 상태, P_RUN이 끝날 때 저장
reg [2:0]  nxt_idx;     //   (그래서 황색 중에 시계가 바뀌어도 변하지 않음)

// ------------------------------------------------------------------
// phase 길이와 타이머 재시작
// ------------------------------------------------------------------
always @(*)
begin
    case(phase)
        P_RUN   : phase_len = seq_night ? NIGHT_STEPS : DAY_STEPS;
        P_EMG   : phase_len = EMG_STEPS;
        default : phase_len = YEL_STEPS;    // P_YEL, P_EMG_Y, P_RET_Y (P_START는 1 클럭)
    endcase
end

// 긴급 버튼은 평상시 phase에서만 받아들임
wire emg_accept = emg_btn && (phase == P_RUN || phase == P_YEL);

assign timer_clr = (phase == P_START) || emg_accept;

// ------------------------------------------------------------------
// 순서의 다음 상태, 시계로부터 실시간 계산
// ------------------------------------------------------------------
//   live_night : 시계가 지금 요구하는 순서 (야간 = 주간 아님)
//   live_idx   : 그것이 실행 중인 순서면 -> idx + 1 (5 다음은 0)
//                다른 순서면              -> 0 (다른 순서의 시작)
wire       live_night = ~is_day;
wire [2:0] live_idx   = (live_night != seq_night) ? 3'd0 :
                        (idx == 3'd5)             ? 3'd0 : idx + 3'd1;

wire [2:0] cur_letter = seq_letter(seq_night, idx);

// ------------------------------------------------------------------
// 메인 FSM: phase 전이, 순서 내 위치
// ------------------------------------------------------------------
always @(posedge clk or negedge rst)
begin
    if(!rst) begin
        phase     <= P_START;
        seq_night <= 1'b1; // 야간
        idx       <= 3'd0;
        nxt_night <= 1'b1;
        nxt_idx   <= 3'd0;
    end
    else begin
        case(phase)
            P_START : begin
                // 리셋 후 첫 클럭: 현재 시각의 순서를 시작
                seq_night <= ~is_day;
                idx       <= 3'd0;
                phase     <= P_RUN;
            end
            P_RUN : begin
                if(emg_accept)
                    phase <= P_EMG_Y;
                else if(phase_done) begin
                    nxt_night <= live_night;    // 황색 뒤에 갈 곳을 기억
                    nxt_idx   <= live_idx;
                    phase     <= P_YEL;
                end
            end
            P_YEL : begin
                if(emg_accept)
                    phase <= P_EMG_Y;           // 원래 상태 = 아직 표시 중인 것 (cur)
                else if(phase_done) begin
                    seq_night <= nxt_night;     // 다음 상태로 이동
                    idx       <= nxt_idx;
                    phase     <= P_RUN;
                end
            end
            P_EMG_Y : if(phase_done) phase <= P_EMG;
            P_EMG   : if(phase_done) phase <= P_RET_Y;
            P_RET_Y : if(phase_done) phase <= P_RUN;   // seq_night / idx 그대로 = 원래 상태
            default : phase <= P_START;
        endcase
    end
end

// ------------------------------------------------------------------
// 램프를 만드는 두 상태
// ------------------------------------------------------------------
always @(*)
begin
    case(phase)
        P_RUN   : begin from_letter = cur_letter; to_letter = seq_letter(live_night, live_idx); end
        P_YEL   : begin from_letter = cur_letter; to_letter = seq_letter(nxt_night, nxt_idx);   end
        P_EMG_Y : begin from_letter = cur_letter; to_letter = L_A;                              end
        P_EMG   : begin from_letter = L_A;        to_letter = cur_letter;                       end
        P_RET_Y : begin from_letter = L_A;        to_letter = cur_letter;                       end
        default : begin from_letter = L_A;        to_letter = L_A;                              end
    endcase
end

assign yellow  = (phase == P_YEL) || (phase == P_EMG_Y) || (phase == P_RET_Y);
assign lamp_en = (phase != P_START);

// ------------------------------------------------------------------
// LCD 정보
// ------------------------------------------------------------------
// 긴급 A와 그 뒤의 황색 동안 LCD는 A를 표시;
// P_EMG_Y 동안은 신호가 아직 이전 상태(황색 포함)이므로 그것을 표시
assign disp_letter = (phase == P_EMG || phase == P_RET_Y) ? L_A : cur_letter;
assign emg_active  = (phase == P_EMG_Y) || (phase == P_EMG) || (phase == P_RET_Y);

endmodule
