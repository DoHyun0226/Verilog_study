"""Content of the commentary: cover, overview, and the per-file chunks."""
from c_main import MAIN
from c_small import DEBOUNCE, ONESHOT, TIMEKEEPER
from c_traffic import TRAFFIC, LAMP
from c_lcd_xdc import LCD, COMMON_XDC, MAIN_XDC
from c_tb import TB, TLB, TLB_XDC

COVER_HTML = """
<div class="cover">
  <div class="kicker">전자전기컴퓨터설계실험 II · 기말 프로젝트</div>
  <h1>사거리 신호등 제어기</h1>
  <div class="sub">소스 코드 해설서</div>
  <hr>
  <table>
    <tr><td>대상 보드</td><td>Combo II-DLD + Traffic lights module</td></tr>
    <tr><td>FPGA</td><td>xc7s75fgga484-1 (Spartan-7)</td></tr>
    <tr><td>도구</td><td>Vivado 2025.2.1</td></tr>
    <tr><td>시스템 클럭</td><td>50 MHz (B6)</td></tr>
    <tr><td>대상 파일</td><td>Final_Project: 소스 7 · 제약 2 · 테스트벤치 1<br>Final_Project_Test_Lamp_Button: 소스 1 · 제약 1 (부록)</td></tr>
    <tr><td>작성일</td><td>2026-11-24</td></tr>
  </table>
</div>
"""

OVERVIEW = """
## 1.1 이 문서를 읽는 법
- 파일 하나가 한 장입니다. 장 첫머리에 파일 경로, 역할, 포트 표가 있습니다.
- **왼쪽**은 원본 파일에서 주석을 모두 지운 코드입니다. 줄 번호는 원본 파일의 줄 번호라, 주석이 있던 자리에서는 번호가 건너뜁니다. 해설 제목 옆의 `L시작–끝`도 원본 줄 번호입니다.
- **오른쪽**은 그 코드의 해설입니다. 해설 앞의 꼬리표는 다음 뜻입니다.

| 꼬리표 | 내용 |
|---|---|
| 용도 | 이 코드(파라미터, always, 인스턴스 …)가 무엇을 위해 있는가 |
| 동작 | 클럭마다 / 입력에 따라 실제로 어떻게 움직이는가 |
| 필요한 이유 | 없거나 다르게 쓰면 무엇이 문제인가, 왜 이 방식을 골랐는가 |
| 값 · 사용처 | 파라미터 값의 근거, 어디서 쓰이고 어디서 바뀌는가 |
| 참고 · 예 · 주의 | 덧붙임, 구체적인 예, 틀리기 쉬운 점 |

## 1.2 기능 요약
| 기능 | 내용 |
|---|---|
| 주간 시퀀스 (08:00 ~ 22:59:59) | A → D → F → E → G → E, 각 5초 |
| 야간 시퀀스 (23:00 ~ 07:59:59) | B → A → C → A → E → H, 각 10초 |
| 황색 | 스테이트 사이 1초. 꺼지는 초록·좌회전 자리에 노랑 |
| 보행 점멸 | 다음 스테이트에서 빨강이 될 보행 초록이 뒤 절반에 0.5초 간격 점멸 |
| 주간 ↔ 야간 | 지금 스테이트(와 황색)가 끝난 뒤 다른 시퀀스의 첫 스테이트로 |
| 긴급 차량 (SM_2) | 황색 1초 → A 15초 → 황색 1초 → 원래 스테이트를 처음부터 |
| Text LCD | 1행 `Time : hh:mm:ss`, 2행 `State: A (night)` / 긴급 `EMG  : …` |
| 시계 배율 (SW3 SW2) | x1 / x10 / x100 / x200. 신호 시간은 실제 시간 그대로 |
| +1시간 (SM_1) | 시만 +1, 분·초 유지 |
| 리셋 (SW1 OFF) | 램프 모두 끔, 시계 00:00:00 |

## 1.3 모듈 계층
```
main                         최상위 (main.v)
├─ btn_debounce  ×2          DB_HOUR, DB_EMG      버튼 채터링 제거
├─ oneshot_universal         O_MAIN (WIDTH = 2)   누른 순간 1클럭 펄스
├─ time_keeper               TK                   시계, 배율, 주간/야간
├─ traffic_ctrl              TC                   신호 상태 머신
│   └─ lamp_pattern  ×2      LP_FROM, LP_TO       스테이트 → 램프 표
└─ lcd_driver                LCD                  Text LCD 쓰기
```

## 1.4 신호 흐름
```
btn_hour ─> btn_debounce ─┐                 ┌─> hour_inc ─> time_keeper ──> hour, min, sec ──┐
btn_emg  ─> btn_debounce ─┴─> oneshot ──────┤                ^      │                        │
scale_sel ─> 2-FF sync ─────────────────────│────────────────┘      │ is_day                 │
                                            │                       v                        │
                                            └─> emg_btn ─────> traffic_ctrl ──> state[23:0] (24 lamps)
                                                                    │                        │
                                                    disp_letter, emg_active                  │
                                                                    v                        v
                                                                line2 (text)                line1 (text)
                                                                    └──> lcd_driver <────────┘
                                                                              │
                                                                LCD_E, LCD_RS, LCD_RW, LCD_DATA
```

## 1.5 설계 전체에 공통인 규칙
- **클럭 하나**: 모든 회로가 50 MHz 클럭 하나로 동작합니다. 느린 동작(시계 1초, 신호 0.5초, LCD 1 ms)은 클럭을 분주하지 않고 1클럭짜리 **인에이블 펄스**(`sec_tick`, `half_tick`, `slot_start`)로 만듭니다. 클럭 도메인이 하나라 도메인 간 동기화가 필요 없고, 타이밍 제약도 `create_clock` 하나면 됩니다.
- **리셋**: SW1, active low, 비동기. 순차 always는 모두 `always @(posedge clk or negedge rst)` 꼴이고 첫 줄이 `if(!rst)`입니다.
- **할당**: 순차 always는 비블로킹 `<=`, 조합 `always @(*)`는 블로킹 `=`. 조합 always는 모든 경우에 값을 줘서(`default`, 맨 앞 기본값) 래치가 생기지 않게 했습니다.
- **비동기 입력**: 스위치와 버튼은 2단 FF로 클럭에 맞춘 뒤 씁니다.
- **시간 → 클럭 수**: 모든 시간은 파라미터 `CLK_HZ`로 계산합니다. 테스트벤치는 `CLK_HZ = 1000`으로 바꿔 같은 동작을 5만 배 빠르게 시뮬레이션합니다.
- **출력은 레지스터에서**: 램프와 LCD 신호는 FF에서 나가므로 글리치가 없습니다.

| 램프 비트 | 내용 | 램프 비트 | 내용 |
|---|---|---|---|
| [23:20] | 동 차량 {R,Y,G,L} | [7:6] | 동 보행 {R,G} |
| [19:16] | 서 차량 | [5:4] | 서 보행 |
| [15:12] | 남 차량 | [3:2] | 남 보행 |
| [11:8] | 북 차량 | [1:0] | 북 보행 |

## 1.6 파일 목록
| 장 | 파일 | 역할 |
|---|---|---|
| 2 | main.v | 최상위 모듈 |
| 3 | btn_debounce.v | 버튼 채터링 제거 (10 ms) |
| 4 | oneshot_trigger.v | 상승 에지 1클럭 펄스 (`oneshot_universal`) |
| 5 | time_keeper.v | 시계 hh:mm:ss, 배율, +1시간, 주간/야간 |
| 6 | traffic_ctrl.v | 신호 상태 머신 |
| 7 | lamp_pattern.v | 스테이트 A ~ H → 램프 24개 표 |
| 8 | lcd_driver.v | Text LCD 두 줄 쓰기 |
| 9 | common.xdc | clk, rst, 램프 24개 핀, `create_clock` |
| 10 | test_main.xdc | 배율 스위치, 버튼 2개, LCD 핀 |
| 11 | tb_main.v | 테스트벤치 |
| 12 | Test_Lamp_Button.v | 부록 A: 램프 테스트 프로젝트 최상위 |
| 13 | test_lamp_btn.xdc | 부록 B: 램프 테스트 버튼 핀 |
"""

TEXT_SECTIONS = [
    dict(title="개요", desc="읽는 법, 기능, 구조, 공통 규칙", body=OVERVIEW),
]

FILES = [MAIN, DEBOUNCE, ONESHOT, TIMEKEEPER, TRAFFIC, LAMP, LCD, COMMON_XDC, MAIN_XDC, TB, TLB, TLB_XDC]
