# test_lamp_btn : Final_Project_Test_Lamp_Button (램프 테스트)의 버튼 핀
#                 (common.xdc와 함께 사용)
#
#   btn : 버튼 SM_1 ~ SM_8, btn[0] = SM_1 -> 상태 A ... btn[7] = SM_8 -> 상태 H

set_property PACKAGE_PIN K4  [get_ports {btn[0]}]       ;# SM_1 -> 상태 A
set_property PACKAGE_PIN N8  [get_ports {btn[1]}]       ;# SM_2 -> 상태 B
set_property PACKAGE_PIN N4  [get_ports {btn[2]}]       ;# SM_3 -> 상태 C
set_property PACKAGE_PIN N1  [get_ports {btn[3]}]       ;# SM_4 -> 상태 D
set_property PACKAGE_PIN P6  [get_ports {btn[4]}]       ;# SM_5 -> 상태 E
set_property PACKAGE_PIN N6  [get_ports {btn[5]}]       ;# SM_6 -> 상태 F
set_property PACKAGE_PIN L5  [get_ports {btn[6]}]       ;# SM_7 -> 상태 G
set_property PACKAGE_PIN J2  [get_ports {btn[7]}]       ;# SM_8 -> 상태 H

set_property IOSTANDARD LVCMOS33 [get_ports {btn[*]}]
