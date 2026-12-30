# common : 클럭, 리셋, 램프 24개 핀
#          (Final_Project_Test_Lamp_Button의 common.xdc와 같음, 둘 다 같게 유지)
#
#   clk   : 메인 클럭 B6, 50 MHz (create_clock은 맨 끝)
#   rst   : DIP 스위치 SW1, active low (SW1 off = 0 -> 리셋, 램프 전부 꺼짐)
#   state : 신호등 모듈의 램프 24개
#             [23:20] 동 차량 {RED, YELLOW, GREEN, LEFT}
#             [19:16] 서 차량
#             [15:12] 남 차량
#             [11: 8] 북 차량
#             [ 7: 6] 동 보행 {RED, GREEN}
#             [ 5: 4] 서 보행
#             [ 3: 2] 남 보행
#             [ 1: 0] 북 보행
#
#   방향은 모듈 보드에 인쇄된 방위를 따른다.
#   실험 핀 표의 방향 이름은 그 방위와 맞지 않는다
#   (보드 테스트로 확인). 핀 표 이름 -> 보드 위 램프 위치:
#     N_* -> 서,  E_* -> 북,  S_* -> 남,  W_* -> 동
#   그래서 아래 각 state[] 묶음에는 그 자리에 있는 핀 표 묶음을 쓴다.
#   또 핀 표의 *_GREEN과 *_LEFT는 보드에서 서로 바뀌어 있다
#   (*_GREEN은 좌회전 화살표를, *_LEFT는 녹색 램프를 켠다).

set_property PACKAGE_PIN B6  [get_ports clk]            ;# Main_clock1
set_property PACKAGE_PIN Y1  [get_ports rst]            ;# SW1 (DIP, active low)

# 차량 신호등
set_property PACKAGE_PIN C17 [get_ports {state[23]}]    ;# 동 RED    (핀 표 W_RED)
set_property PACKAGE_PIN C18 [get_ports {state[22]}]    ;# 동 YELLOW (핀 표 W_YELLOW)
set_property PACKAGE_PIN C19 [get_ports {state[21]}]    ;# 동 GREEN  (핀 표 W_LEFT)
set_property PACKAGE_PIN A20 [get_ports {state[20]}]    ;# 동 LEFT   (핀 표 W_GREEN)
set_property PACKAGE_PIN G14 [get_ports {state[19]}]    ;# 서 RED    (핀 표 N_RED)
set_property PACKAGE_PIN A14 [get_ports {state[18]}]    ;# 서 YELLOW (핀 표 N_YELLOW)
set_property PACKAGE_PIN D15 [get_ports {state[17]}]    ;# 서 GREEN  (핀 표 N_LEFT)
set_property PACKAGE_PIN C16 [get_ports {state[16]}]    ;# 서 LEFT   (핀 표 N_GREEN)
set_property PACKAGE_PIN B13 [get_ports {state[15]}]    ;# 남 RED    (핀 표 S_RED)
set_property PACKAGE_PIN L18 [get_ports {state[14]}]    ;# 남 YELLOW (핀 표 S_YELLOW)
set_property PACKAGE_PIN F15 [get_ports {state[13]}]    ;# 남 GREEN  (핀 표 S_LEFT)
set_property PACKAGE_PIN E16 [get_ports {state[12]}]    ;# 남 LEFT   (핀 표 S_GREEN)
set_property PACKAGE_PIN C12 [get_ports {state[11]}]    ;# 북 RED    (핀 표 E_RED)
set_property PACKAGE_PIN D13 [get_ports {state[10]}]    ;# 북 YELLOW (핀 표 E_YELLOW)
set_property PACKAGE_PIN F10 [get_ports {state[9]}]     ;# 북 GREEN  (핀 표 E_LEFT)
set_property PACKAGE_PIN E11 [get_ports {state[8]}]     ;# 북 LEFT   (핀 표 E_GREEN)

# 보행자 신호등
set_property PACKAGE_PIN E18 [get_ports {state[7]}]     ;# 동 보행 RED   (핀 표 W_W_RED)
set_property PACKAGE_PIN A16 [get_ports {state[6]}]     ;# 동 보행 GREEN (핀 표 W_W_GREEN)
set_property PACKAGE_PIN G13 [get_ports {state[5]}]     ;# 서 보행 RED   (핀 표 N_W_RED)
set_property PACKAGE_PIN F12 [get_ports {state[4]}]     ;# 서 보행 GREEN (핀 표 N_W_GREEN)
set_property PACKAGE_PIN A19 [get_ports {state[3]}]     ;# 남 보행 RED   (핀 표 S_W_RED)
set_property PACKAGE_PIN E19 [get_ports {state[2]}]     ;# 남 보행 GREEN (핀 표 S_W_GREEN)
set_property PACKAGE_PIN C11 [get_ports {state[1]}]     ;# 북 보행 RED   (핀 표 E_W_RED)
set_property PACKAGE_PIN G11 [get_ports {state[0]}]     ;# 북 보행 GREEN (핀 표 E_W_GREEN)

# 보드의 모든 I/O는 3.3 V
set_property IOSTANDARD LVCMOS33 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports rst]
set_property IOSTANDARD LVCMOS33 [get_ports {state[*]}]

# 클럭 : B6는 보드 기본값 50 MHz (주기 20 ns)로 동작한다.
#        Vivado는 이 주기에 맞춰 배치·배선하고 타이밍을 검사한다
#        (타이밍 요약의 WNS / WHS).
create_clock -period 20.000 -name clk [get_ports clk]
