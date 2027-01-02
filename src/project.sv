/*
 * Copyright (c) 2026 Pozhilan Karthikeyan
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Phase 1 (Stage 1a) stub: instantiates all four RM_IHPSG13_1P_256x16_c2_bm_bist
// SRAM macros directly at top level so CI validates macro placement, Metal4 PDN
// stripes (Project.ExtendPowerStripes), DRC, and LVS before full core RTL.
//
// Stub command interface (sampled on posedge clk, all SRAM inputs registered):
//   ui_in[1:0] : SRAM macro select (0..3)
//   ui_in[3:2] : 2'b00 = read addressed word of selected SRAM
//                2'b01 = addr <= uio_in (shared across all 4 macros)
//                2'b10 = write low byte  (A_BM = 16'h00FF) of selected SRAM
//                2'b11 = write high byte (A_BM = 16'hFF00) of selected SRAM
//   ui_in[4]   : uo_out byte select (0 = low byte, 1 = high byte)
//
// Read latency: after a read command is sampled on rising edge T, the SRAM
// sees it on edge T+1 and presents the data on A_DOUT after edge T+2.

module tt_um_pozhilankarthikeyan_protocol_emulator (
    input  logic [7:0] ui_in,    // Dedicated inputs
    output logic [7:0] uo_out,   // Dedicated outputs
    input  logic [7:0] uio_in,   // IOs: Input path
    output logic [7:0] uio_out,  // IOs: Output path
    output logic [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  logic       ena,      // always 1 when the design is powered, so you can ignore it
    input  logic       clk,      // clock
    input  logic       rst_n     // reset_n - low to reset
);

  // Register every SRAM control/data/address input from flip-flops.
  logic [1:0]  sel_q;
  logic [1:0]  cmd_q;
  logic [7:0]  data_q;
  logic        men_q;
  logic [7:0]  addr_q;
  logic [1:0]  rd_sel_q;

  wire         is_write = cmd_q[1];
  wire         is_read  = (cmd_q == 2'b00);
  wire [15:0]  bm       = cmd_q[0] ? 16'hFF00 : 16'h00FF;

  logic [15:0] dout0, dout1, dout2, dout3;
  logic [15:0] dout_mux;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      men_q    <= 1'b0;
      sel_q    <= 2'd0;
      cmd_q    <= 2'b00;
      data_q   <= 8'd0;
      addr_q   <= 8'd0;
      rd_sel_q <= 2'd0;
    end else begin
      men_q  <= 1'b1;
      sel_q  <= ui_in[1:0];
      cmd_q  <= ui_in[3:2];
      data_q <= uio_in;
      if (cmd_q == 2'b01) begin
        addr_q <= data_q;
      end
      if (is_read) begin
        rd_sel_q <= sel_q;
      end
    end
  end

  // Direct top-level instance names match MACROS and PDN_MACRO_CONNECTIONS in src/config.json.
  RM_IHPSG13_1P_256x16_c2_bm_bist sram0 (
      .A_CLK      (clk),
      .A_MEN      (men_q && (sel_q == 2'd0)),
      .A_WEN      (is_write),
      .A_REN      (~is_write),
      .A_ADDR     (addr_q),
      .A_DIN      ({data_q, data_q}),
      .A_DLY      (1'b1),
      .A_DOUT     (dout0),
      .A_BM       (bm),
      .A_BIST_CLK (1'b0),
      .A_BIST_EN  (1'b0),
      .A_BIST_MEN (1'b0),
      .A_BIST_WEN (1'b0),
      .A_BIST_REN (1'b0),
      .A_BIST_ADDR(8'd0),
      .A_BIST_DIN (16'd0),
      .A_BIST_BM  (16'd0)
  );

  RM_IHPSG13_1P_256x16_c2_bm_bist sram1 (
      .A_CLK      (clk),
      .A_MEN      (men_q && (sel_q == 2'd1)),
      .A_WEN      (is_write),
      .A_REN      (~is_write),
      .A_ADDR     (addr_q),
      .A_DIN      ({data_q, data_q}),
      .A_DLY      (1'b1),
      .A_DOUT     (dout1),
      .A_BM       (bm),
      .A_BIST_CLK (1'b0),
      .A_BIST_EN  (1'b0),
      .A_BIST_MEN (1'b0),
      .A_BIST_WEN (1'b0),
      .A_BIST_REN (1'b0),
      .A_BIST_ADDR(8'd0),
      .A_BIST_DIN (16'd0),
      .A_BIST_BM  (16'd0)
  );

  RM_IHPSG13_1P_256x16_c2_bm_bist sram2 (
      .A_CLK      (clk),
      .A_MEN      (men_q && (sel_q == 2'd2)),
      .A_WEN      (is_write),
      .A_REN      (~is_write),
      .A_ADDR     (addr_q),
      .A_DIN      ({data_q, data_q}),
      .A_DLY      (1'b1),
      .A_DOUT     (dout2),
      .A_BM       (bm),
      .A_BIST_CLK (1'b0),
      .A_BIST_EN  (1'b0),
      .A_BIST_MEN (1'b0),
      .A_BIST_WEN (1'b0),
      .A_BIST_REN (1'b0),
      .A_BIST_ADDR(8'd0),
      .A_BIST_DIN (16'd0),
      .A_BIST_BM  (16'd0)
  );

  RM_IHPSG13_1P_256x16_c2_bm_bist sram3 (
      .A_CLK      (clk),
      .A_MEN      (men_q && (sel_q == 2'd3)),
      .A_WEN      (is_write),
      .A_REN      (~is_write),
      .A_ADDR     (addr_q),
      .A_DIN      ({data_q, data_q}),
      .A_DLY      (1'b1),
      .A_DOUT     (dout3),
      .A_BM       (bm),
      .A_BIST_CLK (1'b0),
      .A_BIST_EN  (1'b0),
      .A_BIST_MEN (1'b0),
      .A_BIST_WEN (1'b0),
      .A_BIST_REN (1'b0),
      .A_BIST_ADDR(8'd0),
      .A_BIST_DIN (16'd0),
      .A_BIST_BM  (16'd0)
  );

  always_comb begin
    case (rd_sel_q)
      2'd0:    dout_mux = dout0;
      2'd1:    dout_mux = dout1;
      2'd2:    dout_mux = dout2;
      default: dout_mux = dout3;
    endcase
  end

  assign uo_out  = ui_in[4] ? dout_mux[15:8] : dout_mux[7:0];
  assign uio_out = 8'b0;
  assign uio_oe  = 8'b0;

  // List all unused inputs to prevent warnings
  logic _unused;
  assign _unused = &{ena, ui_in[7:5], 1'b0};

endmodule
