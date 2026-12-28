//////////////////////////////////////////////////////////////////////////////////
// Company: NewAE
// Engineer: Jean-Pierre Thibault
// 
// Create Date: 
// Design Name: 
// Module Name: reg_trace
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: Register block for trace module. To be paired with
// cw305_usb_reg_fe.v.
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

`default_nettype none
`timescale 1ns / 1ps
`include "defines_trace.v"

module reg_trace #(
   parameter pBYTECNT_SIZE = 7,
   parameter pBUFFER_SIZE = 64, // in bits
   parameter pMATCH_RULES = 8,
   parameter pSELECT = `TRACE_REG_SELECT,
   parameter pREGISTERED_READ = 1
)(
// Interface to cw305_usb_reg_fe:
   input  wire                                  usb_clk,
   input  wire [7:0]                            reg_address,  // Address of register
   input  wire [pBYTECNT_SIZE-1:0]              reg_bytecnt,  // Current byte count
   output wire [7:0]                            read_data,       //
   input  wire [7:0]                            write_data,      //
   input  wire                                  reg_read,        // Read flag. One clock cycle AFTER this flag is high
                                                                 // valid data must be present on the read_data bus
   input  wire                                  reg_write,       // Write flag. When high on rising edge valid data is
                                                                 // present on write_data
   input  wire                                  reg_addrvalid,   // Address valid flag

// Interface to top level:
   output wire [4:0]                            O_clksettings,
   output wire [1:0]                            O_fe_clk_sel,
   output wire                                  O_trace_en,
   output wire [7:0]                            O_trace_userio_dir,

// Interface to trace_trigger:
   input  wire                                  I_synchronized,
   input  wire                                  I_swo_cdc_overflow,
   input  wire [31:0]                           I_trigger_frequency,
   input  wire [31:0]                           I_fe_frequency,

   output wire [pMATCH_RULES-1:0]               O_pattern_enable,
   output wire [pMATCH_RULES-1:0]               O_pattern_trig_enable,
   output wire [2:0]                            O_trace_width,
   output wire                                  O_soft_trig_passthru,
   output wire                                  O_soft_trig_enable,
   output wire                                  O_capture_raw,
   output wire                                  O_record_syncs,

   output wire [pBUFFER_SIZE-1:0]               O_trace_pattern0,
   output wire [pBUFFER_SIZE-1:0]               O_trace_pattern1,
   output wire [pBUFFER_SIZE-1:0]               O_trace_pattern2,
   output wire [pBUFFER_SIZE-1:0]               O_trace_pattern3,
   output wire [pBUFFER_SIZE-1:0]               O_trace_pattern4,
   output wire [pBUFFER_SIZE-1:0]               O_trace_pattern5,
   output wire [pBUFFER_SIZE-1:0]               O_trace_pattern6,
   output wire [pBUFFER_SIZE-1:0]               O_trace_pattern7,

   output wire [pBUFFER_SIZE-1:0]               O_trace_mask0,
   output wire [pBUFFER_SIZE-1:0]               O_trace_mask1,
   output wire [pBUFFER_SIZE-1:0]               O_trace_mask2,
   output wire [pBUFFER_SIZE-1:0]               O_trace_mask3,
   output wire [pBUFFER_SIZE-1:0]               O_trace_mask4,
   output wire [pBUFFER_SIZE-1:0]               O_trace_mask5,
   output wire [pBUFFER_SIZE-1:0]               O_trace_mask6,
   output wire [pBUFFER_SIZE-1:0]               O_trace_mask7,

   input  wire [7:0]                            I_trace_count0,
   input  wire [7:0]                            I_trace_count1,
   input  wire [7:0]                            I_trace_count2,
   input  wire [7:0]                            I_trace_count3,
   input  wire [7:0]                            I_trace_count4,
   input  wire [7:0]                            I_trace_count5,
   input  wire [7:0]                            I_trace_count6,
   input  wire [7:0]                            I_trace_count7,

   input  wire [pBUFFER_SIZE-1:0]               I_matched_data,
   input  wire [pBUFFER_SIZE-1:0]               I_revbuffer,

   output wire                                  O_swo_enable,
   output wire [15:0]                           O_swo_bitrate_div,
   output wire [1:0]                            O_uart_stop_bits,
   output wire [3:0]                            O_uart_data_bits,
   output wire                                  O_uart_parity_bit,
   output wire                                  O_uart_parity_enabled,
   output wire                                  O_uart_parity_accept_errors,

   output wire                                  O_reset_sync,
    
   input wire  [22:0]                           I_fe_clock_count,

   output wire                                  uart_reset,
   input  wire [2:0]                            uart_state,

   output wire                                  O_phase_load,
   output wire [15:0]                           O_phase_requested,
   input  wire                                  I_phase_done,
   input  wire                                  I_phase_locked,
   output wire                                  O_traceclk_shift_en,

   output wire                                  O_ramp_test,

   output wire                                  selected

);


   wire [63:0] name = {8'h65, 8'h63, 8'h61, 8'h72, 8'h54, 8'h6d, 8'h72, 8'h41}; // ASCII for 'ArmTrace'
   reg  [7:0] reg_read_data;
   wire [7:0] rev = 8'h01;
   wire [63:0] trace_count;
   reg  reset_sync;
   reg  reset_sync_r;
   reg  [7:0] read_data_r;
   reg  phase_done_reg;
   reg  [2:0] reg_uart_parity_setting;

   assign O_uart_parity_bit = reg_uart_parity_setting[0];
   assign O_uart_parity_enabled = reg_uart_parity_setting[1];
   assign O_uart_parity_accept_errors = reg_uart_parity_setting[2];

   assign selected = reg_addrvalid & reg_address[7:6] == pSELECT;
   wire [5:0] address = reg_address[5:0];
   wire [31:0] fe_clock_count_extended = {9'b0, I_fe_clock_count};


   //////////////////////////////////
   // read logic:
   //////////////////////////////////

   always @(*) begin
      if (selected && reg_read) begin
         case (address)
            `REG_NAME:                  reg_read_data = name[reg_bytecnt[2:0]*8 +: 8];
            `REG_REV:                   reg_read_data = rev;
            `REG_CLKSETTINGS:           reg_read_data = {3'b0, O_clksettings};

            `REG_PATTERN_ENABLE:        reg_read_data = O_pattern_enable;
            `REG_PATTERN_TRIG_ENABLE:   reg_read_data = O_pattern_trig_enable;
            `REG_TRACE_WIDTH:           reg_read_data = {5'b0, O_trace_width};
            `REG_SOFT_TRIG_PASSTHRU:    reg_read_data = {7'b0, O_soft_trig_passthru};
            `REG_SOFT_TRIG_ENABLE:      reg_read_data = {7'b0, O_soft_trig_enable};
            `REG_CAPTURE_RAW:           reg_read_data = {7'b0, O_capture_raw};

            `REG_SYNCHRONIZED:          reg_read_data = {7'b0, I_synchronized};
            `REG_STAT:                  reg_read_data = {7'b0, I_swo_cdc_overflow};
            `REG_TRIGGER_FREQ:          reg_read_data = I_trigger_frequency[reg_bytecnt[1:0]*8 +: 8];
            `REG_FE_FREQ:               reg_read_data = I_fe_frequency[reg_bytecnt[1:0]*8 +: 8];

            `REG_TRACE_PATTERN0:        reg_read_data = O_trace_pattern0[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_PATTERN1:        reg_read_data = O_trace_pattern1[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_PATTERN2:        reg_read_data = O_trace_pattern2[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_PATTERN3:        reg_read_data = O_trace_pattern3[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_PATTERN4:        reg_read_data = O_trace_pattern4[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_PATTERN5:        reg_read_data = O_trace_pattern5[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_PATTERN6:        reg_read_data = O_trace_pattern6[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_PATTERN7:        reg_read_data = O_trace_pattern7[reg_bytecnt[2:0]*8 +: 8];

            `REG_TRACE_MASK0:           reg_read_data = O_trace_mask0[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_MASK1:           reg_read_data = O_trace_mask1[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_MASK2:           reg_read_data = O_trace_mask2[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_MASK3:           reg_read_data = O_trace_mask3[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_MASK4:           reg_read_data = O_trace_mask4[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_MASK5:           reg_read_data = O_trace_mask5[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_MASK6:           reg_read_data = O_trace_mask6[reg_bytecnt[2:0]*8 +: 8];
            `REG_TRACE_MASK7:           reg_read_data = O_trace_mask7[reg_bytecnt[2:0]*8 +: 8];

            `REG_TRACE_COUNT:           reg_read_data = trace_count[reg_bytecnt[2:0]*8 +: 8];

            `REG_RECORD_SYNCS:          reg_read_data = {7'b0, O_record_syncs};
            `REG_MATCHED_DATA:          reg_read_data = I_matched_data[reg_bytecnt[2:0]*8 +: 8];
            `REG_BUFFER:                reg_read_data = I_revbuffer[reg_bytecnt[2:0]*8 +: 8];

            `REG_SWO_ENABLE:            reg_read_data = {7'b0, O_swo_enable};
            `REG_SWO_BITRATE_DIV:       reg_read_data = O_swo_bitrate_div[reg_bytecnt[0]*8 +: 8];
            `REG_UART_STOP_BITS:        reg_read_data = {6'b0, O_uart_stop_bits};
            `REG_UART_DATA_BITS:        reg_read_data = {4'b0, O_uart_data_bits};
            `REG_UART_PARITY_SETTING:   reg_read_data = {5'b0, reg_uart_parity_setting};

            `REG_TRACE_EN:              reg_read_data = {7'b0, O_trace_en};
            `REG_FE_CLOCK_SEL:          reg_read_data = {6'b0, O_fe_clk_sel};
            `REG_FE_CLOCK_COUNT:        reg_read_data = fe_clock_count_extended[reg_bytecnt[1:0]*8 +: 8];

            `REG_TRACE_USERIO_DIR:      reg_read_data = O_trace_userio_dir;
            `REG_UART:                  reg_read_data = {5'b0, uart_state};

            `REG_TRACECLK_PHASE:        reg_read_data = {6'b0, I_phase_locked, phase_done_reg};
            `REG_TRACECLK_SHIFT_EN:     reg_read_data = {7'b0, O_traceclk_shift_en};

            `REG_TRACE_TEST:            reg_read_data = {7'b0, O_ramp_test};

            default:                    reg_read_data = 0;

         endcase
      end
      else
         reg_read_data = 0;
   end


   // Register output read data to ease timing. If you need data one clock
   // cycle earlier, simply remove this stage.
   always @(posedge usb_clk)
      read_data_r <= reg_read_data;

   assign read_data = pREGISTERED_READ? read_data_r : reg_read_data;

   assign trace_count = {I_trace_count0,
                         I_trace_count1,
                         I_trace_count2,
                         I_trace_count3,
                         I_trace_count4,
                         I_trace_count5,
                         I_trace_count6,
                         I_trace_count7};

   reg [4:0] clksettings_reg = 0;
   reg [pMATCH_RULES-1:0] pattern_enable_reg = 0;
   reg [pMATCH_RULES-1:0] pattern_trig_enable_reg = 0;
   reg [2:0] trace_width_reg = 4;    // default to 4-lane operation, matching default FW setting
   reg soft_trig_passthru_reg = 1;
   reg soft_trig_enable_reg = 1;
   reg capture_raw_reg = 1;
   reg [pBUFFER_SIZE-1:0] trace_pattern0_reg = 0;
   reg [pBUFFER_SIZE-1:0] trace_pattern1_reg = 0;
   reg [pBUFFER_SIZE-1:0] trace_pattern2_reg = 0;
   reg [pBUFFER_SIZE-1:0] trace_pattern3_reg = 0;
   reg [pBUFFER_SIZE-1:0] trace_pattern4_reg = 0;
   reg [pBUFFER_SIZE-1:0] trace_pattern5_reg = 0;
   reg [pBUFFER_SIZE-1:0] trace_pattern6_reg = 0;
   reg [pBUFFER_SIZE-1:0] trace_pattern7_reg = 0;
   reg [pBUFFER_SIZE-1:0] trace_mask0_reg = {pBUFFER_SIZE{1'b1}};
   reg [pBUFFER_SIZE-1:0] trace_mask1_reg = {pBUFFER_SIZE{1'b1}};
   reg [pBUFFER_SIZE-1:0] trace_mask2_reg = {pBUFFER_SIZE{1'b1}};
   reg [pBUFFER_SIZE-1:0] trace_mask3_reg = {pBUFFER_SIZE{1'b1}};
   reg [pBUFFER_SIZE-1:0] trace_mask4_reg = {pBUFFER_SIZE{1'b1}};
   reg [pBUFFER_SIZE-1:0] trace_mask5_reg = {pBUFFER_SIZE{1'b1}};
   reg [pBUFFER_SIZE-1:0] trace_mask6_reg = {pBUFFER_SIZE{1'b1}};
   reg [pBUFFER_SIZE-1:0] trace_mask7_reg = {pBUFFER_SIZE{1'b1}};
   reg [15:0] swo_bitrate_div_reg = 7;
   reg swo_enable_reg = 0;
   reg [1:0] uart_stop_bits_reg = 1;
   reg [3:0] uart_data_bits_reg = 8;
   reg record_syncs_reg = 0;
   reg [1:0] fe_clk_sel_reg = 2; // default to USB
   reg trace_en_reg = 0;
   reg [7:0] trace_userio_dir_reg = 8'b00000011; // 7-4:trace data inputs; 3:nRESET; 2:TDO/SWO; 1-0:outputs for JTAG to SWD switching
   reg phase_load_reg = 0;
   reg [15:0] phase_requested_reg = 0;
   reg traceclk_shift_en_reg = 0;
   reg ramp_test_reg = 0;
   reg uart_reset_reg = 0;

   assign O_clksettings         = clksettings_reg;
   assign O_pattern_enable      = pattern_enable_reg;
   assign O_pattern_trig_enable = pattern_trig_enable_reg;
   assign O_trace_width         = trace_width_reg;
   assign O_soft_trig_passthru  = soft_trig_passthru_reg;
   assign O_soft_trig_enable    = soft_trig_enable_reg;
   assign O_capture_raw         = capture_raw_reg;
   assign O_trace_pattern0      = trace_pattern0_reg;
   assign O_trace_pattern1      = trace_pattern1_reg;
   assign O_trace_pattern2      = trace_pattern2_reg;
   assign O_trace_pattern3      = trace_pattern3_reg;
   assign O_trace_pattern4      = trace_pattern4_reg;
   assign O_trace_pattern5      = trace_pattern5_reg;
   assign O_trace_pattern6      = trace_pattern6_reg;
   assign O_trace_pattern7      = trace_pattern7_reg;
   assign O_trace_mask0         = trace_mask0_reg;
   assign O_trace_mask1         = trace_mask1_reg;
   assign O_trace_mask2         = trace_mask2_reg;
   assign O_trace_mask3         = trace_mask3_reg;
   assign O_trace_mask4         = trace_mask4_reg;
   assign O_trace_mask5         = trace_mask5_reg;
   assign O_trace_mask6         = trace_mask6_reg;
   assign O_trace_mask7         = trace_mask7_reg;
   assign O_swo_bitrate_div     = swo_bitrate_div_reg;
   assign O_swo_enable          = swo_enable_reg;
   assign O_uart_stop_bits      = uart_stop_bits_reg;
   assign O_uart_data_bits      = uart_data_bits_reg;
   assign O_record_syncs        = record_syncs_reg;
   assign O_fe_clk_sel          = fe_clk_sel_reg;
   assign O_trace_en            = trace_en_reg;
   assign O_trace_userio_dir    = trace_userio_dir_reg;
   assign O_phase_load          = phase_load_reg;
   assign O_phase_requested     = phase_requested_reg;
   assign O_traceclk_shift_en   = traceclk_shift_en_reg;
   assign O_ramp_test           = ramp_test_reg;
   assign uart_reset            = uart_reset_reg;


   //////////////////////////////////
   // write logic (USB clock domain):
   //////////////////////////////////
   always @(posedge usb_clk) begin
      if (selected && reg_write) begin
         case (address)
            `REG_CLKSETTINGS:        clksettings_reg <= write_data;

            `REG_PATTERN_ENABLE:     pattern_enable_reg <= write_data[pMATCH_RULES-1:0];
            `REG_PATTERN_TRIG_ENABLE:pattern_trig_enable_reg <= write_data[pMATCH_RULES-1:0];
            `REG_TRACE_WIDTH:        trace_width_reg <= write_data[2:0];
            `REG_SOFT_TRIG_PASSTHRU: soft_trig_passthru_reg <= write_data[0];
            `REG_SOFT_TRIG_ENABLE:   soft_trig_enable_reg <= write_data[0];
            `REG_CAPTURE_RAW:        capture_raw_reg <= write_data[0];
            `REG_RECORD_SYNCS:       record_syncs_reg <= write_data[0];

            `REG_TRACE_PATTERN0:     trace_pattern0_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_PATTERN1:     trace_pattern1_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_PATTERN2:     trace_pattern2_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_PATTERN3:     trace_pattern3_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_PATTERN4:     trace_pattern4_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_PATTERN5:     trace_pattern5_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_PATTERN6:     trace_pattern6_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_PATTERN7:     trace_pattern7_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;

            `REG_TRACE_MASK0:        trace_mask0_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_MASK1:        trace_mask1_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_MASK2:        trace_mask2_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_MASK3:        trace_mask3_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_MASK4:        trace_mask4_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_MASK5:        trace_mask5_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_MASK6:        trace_mask6_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_TRACE_MASK7:        trace_mask7_reg[reg_bytecnt[2:0]*8 +: 8] <= write_data;
            `REG_SWO_ENABLE:         swo_enable_reg <= write_data[0];
            `REG_SWO_BITRATE_DIV:    swo_bitrate_div_reg[reg_bytecnt[0]*8 +: 8] <= write_data;
            `REG_UART_STOP_BITS:     uart_stop_bits_reg <= write_data[1:0];
            `REG_UART_DATA_BITS:     uart_data_bits_reg <= write_data[3:0];
            `REG_UART_PARITY_SETTING:reg_uart_parity_setting <= write_data[2:0];
            `REG_FE_CLOCK_SEL:       fe_clk_sel_reg <= write_data[1:0];
            `REG_TRACE_EN:           trace_en_reg <= write_data[0];
            `REG_TRACE_USERIO_DIR:   trace_userio_dir_reg <= write_data;
            `REG_TRACECLK_SHIFT_EN:  traceclk_shift_en_reg <= write_data[0];
            `REG_TRACE_TEST:         ramp_test_reg <= write_data[0];

         endcase
      end

      // RESYNC register is special:
      if (selected && reg_write && (address == `REG_TRACE_RESET_SYNC))
         reset_sync <= 1'b1;
      else 
         reset_sync <= 1'b0;
      reset_sync_r <= reset_sync;

      // REG_UART register is special:
      if (selected && reg_write && (address == `REG_UART))
         uart_reset_reg <= 1'b1;
      else 
         uart_reset_reg <= 1'b0;

      // REG_TRACECLK_PHASE register is special:
      if (selected && reg_write && (address == `REG_TRACECLK_PHASE)) begin
         phase_requested_reg[reg_bytecnt[0]*8 +: 8] <= write_data;
         if (reg_bytecnt == 1)
             phase_load_reg <= 1'b1;
         else
             phase_load_reg <= 1'b0;
      end
      else 
          phase_load_reg <= 1'b0;
      if (phase_load_reg)
          phase_done_reg <= 1'b0;
      else if (I_phase_done)
          phase_done_reg <= 1'b1;

   end

   assign O_reset_sync = reset_sync & ~reset_sync_r;


   `ifdef ILA_REG_TRACE

       ila_2 U_reg_ila (
	.clk            (usb_clk),                      // input wire clk
	.probe0         (reg_address[7:0]),             // input wire [7:0]  probe0  
	.probe1         (reg_bytecnt),                  // input wire [6:0]  probe1 
	.probe2         (read_data),                    // input wire [7:0]  probe2 
	.probe3         (write_data),                   // input wire [7:0]  probe3 
	.probe4         (reg_read),                     // input wire [0:0]  probe4 
	.probe5         (reg_write),                    // input wire [0:0]  probe5 
	.probe6         (reg_addrvalid),                // input wire [0:0]  probe6 
	.probe7         (reg_read_data),                // input wire [7:0]  probe7 
	.probe8         (selected),                     // input wire [0:0]  probe8 
	.probe9         (O_pattern_enable),             // input wire [7:0]  probe9
	.probe10        (O_fe_clk_sel)                  // input wire [1:0]  probe10
       );


   `endif

endmodule

`default_nettype wire
