// Forced collision test for the program loader (Icarus Verilog, see README):
// while the loader is busy, the CPU's 2114 write strobe is forced high on every
// clock, sweeping all 1024 cells, once with data 0 and once with data F. A cell
// cannot hold both, so in one of the two runs every cell gets a forced write that
// would change it. None of them may land: loading G-FIRST over BLOCKADE this way
// must give the same 2114 as loading G-FIRST alone.
`timescale 1ns/1ns
module tb_collide;
reg clk = 0;
always #10 clk = ~clk;

reg        reset = 1'b1, dl = 1'b0, wr = 1'b0;
reg  [7:0] db = 0;
wire       ld_we, ld_busy, ld_wait, executed;
wire [7:0] ld_addr;
wire [11:0] ld_word;
wire [23:0] ld_keys;

mic_loader loader(.clk(clk), .reset(reset), .download(dl), .wr(wr), .din(db), .executed(executed),
	.we(ld_we), .addr(ld_addr), .word(ld_word), .busy(ld_busy), .waitreq(ld_wait), .keys(ld_keys));
microtronic board(.clk(clk), .reset(reset), .step(1'b0), .keys(ld_keys), .din(4'd0), .patch(16'd0), .clock_in(3'd0),
	.dout(), .inputs(), .clk1hz(), .r(), .o(), .executed(executed),
	.ld_busy(ld_busy), .ld_we(ld_we), .ld_addr(ld_addr), .ld_word(ld_word), .seg_level(), .led_level());

// the forced CPU write: address = ctr (bank ctr[9:8]), R7..R10 = ~data
reg  [9:0] ctr = 0;
reg  [3:0] fdata = 4'h0;                                                   // the nibble the cell would get
wire [15:0] fr = {2'b00, 1'b1, 2'b00, ~fdata, 1'b0, ctr[9:8], ctr[7:4]};  // R13 high, R4/R5 bank, R0-R3 A4-A7
wire  [7:0] fo = {4'd0, ctr[3:0]};                                         // O0-O3 A0-A3
integer    strobes = 0;
reg  [1023:0] hit = 0;                                                     // cells the forced writes aimed at
always @(posedge clk) begin
	ctr <= ctr + 1'd1;
	if (board.cpu.ostrobe && board.cpu.r[13]) begin strobes = strobes + 1; hit[ctr] = 1'b1; end
end

function [31:0] sramhash;
	integer i;
	reg [31:0] h;
	begin
		h = 32'd2166136261;
		for (i = 0; i < 1024; i = i + 1) begin
			h = h ^ (i < 256 ? board.bank0[i & 255] : i < 512 ? board.bank1[i & 255] : i < 768 ? board.bank2[i & 255] : board.bank3[i & 255]);
			h = h * 32'd16777619;
		end
		sramhash = h;
	end
endfunction

task load(input [8*256-1:0] fn, input forced);
	integer f, c, n;
	begin
		f = $fopen(fn, "rb");
		if (f == 0) begin $display("cannot open %0s", fn); $finish; end
		if (forced) begin
			force board.cpu.ostrobe = ld_busy;
			force board.cpu.r = fr;
			force board.cpu.o = fo;
		end
		@(negedge clk) dl = 1'b1;
		n = 0;
		c = $fgetc(f);
		while (c >= 0) begin
			@(negedge clk); n = n + 1; while (ld_wait) begin @(negedge clk); n = n + 1; end
			db = c; wr = 1'b1;
			@(negedge clk) wr = 1'b0;
			@(negedge clk); n = n + 2;
			c = $fgetc(f);
		end
		$fclose(f);
		while (n < 1100) begin @(negedge clk); n = n + 1; end       // a pause in the transfer: sweep all cells
		@(negedge clk) dl = 1'b0;
		while (ld_busy) @(negedge clk);
		if (forced) begin release board.cpu.ostrobe; release board.cpu.r; release board.cpu.o; end
		repeat (4) @(negedge clk);
	end
endtask

reg [31:0] alone, over0, overf;
integer    s0, c0;
reg [8*256-1:0] first, other;
initial begin
	if (!$value$plusargs("mic=%s", first)) first = "dist/games/Microtronic/Guide/G-FIRST.MIC";
	if (!$value$plusargs("other=%s", other)) other = "dist/games/Microtronic/Busch/BLOCKADE.MIC";
	repeat (3) @(negedge clk); reset = 1'b0;
	load(first, 0);  alone = sramhash();
	load(other, 0);
	fdata = 4'h0; strobes = 0; hit = 0;
	load(first, 1);  over0 = sramhash(); s0 = strobes; c0 = $countones(hit);
	load(other, 0);
	fdata = 4'hf; strobes = 0; hit = 0;
	load(first, 1);  overf = sramhash();
	$display("2114 after a clean load %08x; loaded over another program with forced CPU writes of 0 (%0d strobes, %0d of the 1024 cells) %08x, of F (%0d strobes, %0d cells) %08x: %s",
		alone, s0, c0, over0, strobes, $countones(hit), overf, alone == over0 && alone == overf ? "PASS" : "FAIL");
	$finish;
end
endmodule
