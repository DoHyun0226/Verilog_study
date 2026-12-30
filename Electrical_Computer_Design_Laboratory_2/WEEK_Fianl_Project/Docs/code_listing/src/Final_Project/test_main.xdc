# test_main : 신호등 제어기의 스위치, 버튼, 텍스트 LCD 핀
#             (common.xdc와 함께 사용)
#
#   scale_sel : DIP 스위치 SW3 SW2, 신호등 시각의 배속
#                 SW3 SW2 = off off -> x1, off on -> x10, on off -> x100, on on -> x200
#   btn_hour  : 버튼 SM_1, +1 시간
#   btn_emg   : 버튼 SM_2, 긴급 차량 (상태 A 15 초)
#   LCD_*     : 16 x 2 텍스트 LCD, LCD_DATA[0] = LCD_D0
#
#   clk (B6), rst (SW1)와 램프 24개는 common.xdc에 있다.
#   클럭은 보드 기본값 50 MHz 그대로; 각 모듈이 직접 분주한다
#   (main.v의 CLK_HZ 파라미터).

set_property PACKAGE_PIN W3 [get_ports {scale_sel[0]}]   ;# SW2 (DIP)
set_property PACKAGE_PIN U2 [get_ports {scale_sel[1]}]   ;# SW3 (DIP)

set_property PACKAGE_PIN K4 [get_ports btn_hour]         ;# SM_1 (+1 시간)
set_property PACKAGE_PIN N8 [get_ports btn_emg]          ;# SM_2 (긴급)

# 텍스트 LCD
set_property PACKAGE_PIN A6 [get_ports LCD_E]            ;# LCD_E
set_property PACKAGE_PIN G6 [get_ports LCD_RS]           ;# LCD_RS
set_property PACKAGE_PIN D6 [get_ports LCD_RW]           ;# LCD_RW
set_property PACKAGE_PIN A4 [get_ports {LCD_DATA[0]}]    ;# LCD_D0
set_property PACKAGE_PIN B2 [get_ports {LCD_DATA[1]}]    ;# LCD_D1
set_property PACKAGE_PIN C3 [get_ports {LCD_DATA[2]}]    ;# LCD_D2
set_property PACKAGE_PIN D4 [get_ports {LCD_DATA[3]}]    ;# LCD_D3
set_property PACKAGE_PIN A2 [get_ports {LCD_DATA[4]}]    ;# LCD_D4
set_property PACKAGE_PIN C5 [get_ports {LCD_DATA[5]}]    ;# LCD_D5
set_property PACKAGE_PIN C1 [get_ports {LCD_DATA[6]}]    ;# LCD_D6
set_property PACKAGE_PIN D1 [get_ports {LCD_DATA[7]}]    ;# LCD_D7

# 보드의 모든 I/O는 3.3 V
set_property IOSTANDARD LVCMOS33 [get_ports {scale_sel[*]}]
set_property IOSTANDARD LVCMOS33 [get_ports btn_hour]
set_property IOSTANDARD LVCMOS33 [get_ports btn_emg]
set_property IOSTANDARD LVCMOS33 [get_ports LCD_E]
set_property IOSTANDARD LVCMOS33 [get_ports LCD_RS]
set_property IOSTANDARD LVCMOS33 [get_ports LCD_RW]
set_property IOSTANDARD LVCMOS33 [get_ports {LCD_DATA[*]}]
