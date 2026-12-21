// ============================================================================
//  liet_hdmi —— HDMI 屏幕
//
//  ISA intrinsic:
//    __hdmi(addr, data)     ->  hdmi_str r2, r1
//    __clear_screen()       ->  清屏
// ============================================================================

#ifndef LIET_HDMI_H
#define LIET_HDMI_H

#include "liet_core.h"

#define L2_HdmiWrite(addr, data)    __hdmi((addr), (data))
#define L2_HdmiClearScreen()        __clear_screen()

#endif // LIET_HDMI_H