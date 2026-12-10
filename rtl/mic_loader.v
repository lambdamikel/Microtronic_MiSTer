// Loads a .MIC program file as it streams in from the SD card.
//
// The format is the text format of the Busch-2090 software archive and the
// browser emulator: '#' or ';' starts a comment that runs to the end of the
// line, "@ hh" sets the address, and every three-digit hex word is one
// instruction, stored at the address and the address advanced.  Like the
// emulator, it forgives the usual OCR slips: O, o and Q read as 0, I and l as 1.
//
// A load does what the emulator's "Open file" does (js/ui.js loadText):
//   1. reset the CPU (a warm reset: the TMS1600 RAM and the 1 Hz clock keep going),
//   2. clear all 256 program words to 000,
//   3. store the words of the file,
//   4. after 30 000 instruction cycles type HALT NEXT 0 0 (each key held for
//      8 000 cycles, 8 000 cycles apart), so the display shows address 00.
// From the start of the transfer until the last word is stored, busy holds the
// CPU in reset and blocks its 2114 writes, so nothing the firmware does can
// overwrite a loaded word.  The clear takes 256 clocks; waitreq (ioctl_wait)
// holds the file transfer off meanwhile.  A reset cancels the typing.

module mic_loader
(
	input             clk,
	input             reset,         // board reset: cancels the HALT NEXT 0 0 typing
	input             download,      // file transfer active
	input             wr,            // byte strobe
	input       [7:0] din,
	input             executed,      // one clock after each instruction cycle

	output reg        we,            // one clock per instruction word
	output reg  [7:0] addr,
	output reg [11:0] word,
	output            busy,          // CPU held in reset, its 2114 writes blocked
	output            waitreq,       // hold the transfer off (to ioctl_wait)
	output     [23:0] keys           // keypad keys typed after the load, bit = column*4 + row
);

localparam NORMAL = 2'd0, COMMENT = 2'd1, ADDRESS = 2'd2;
reg  [1:0] st;
reg [11:0] acc;
reg  [2:0] nd;              // digits in acc (saturates at 7)
reg  [7:0] next;            // address of the next word
reg        dl = 1'b0;
reg        clr = 1'b0;      // clearing the 256 words
reg  [7:0] ca;              // clear address

wire       start = download && !dl;
assign     busy    = download || dl || clr || we;
assign     waitreq = start || clr;

wire       isdig = (din >= "0" && din <= "9");
wire       is0   = din == "O" || din == "o" || din == "Q";
wire       is1   = din == "I" || din == "l";
wire       ishex = isdig || is0 || is1 || (din >= "A" && din <= "F") || (din >= "a" && din <= "f");
wire [3:0] hv    = is0 ? 4'd0 : is1 ? 4'd1 : isdig ? din[3:0] : din[3:0] + 4'd9;

always @(posedge clk) begin
	we <= 1'b0;
	dl <= download;
	if (start) begin st <= NORMAL; acc <= 0; nd <= 0; next <= 0; clr <= 1'b1; ca <= 0; end
	else if (clr) begin                                    // word ca := 000
		we <= 1'b1; addr <= ca; word <= 12'd0;
		ca <= ca + 1'd1;
		if (ca == 8'd255) clr <= 1'b0;
	end
	else if (!download && dl) begin                        // end of file: store a word in progress
		if (st == NORMAL && nd == 3) begin we <= 1'b1; addr <= next; word <= acc; end
	end
	else if (download && wr) begin
		if (st == COMMENT) begin
			if (din == 8'h0a) st <= NORMAL;
		end
		else if (ishex) begin
			acc <= {acc[7:0], hv};
			if (nd != 7) nd <= nd + 1'd1;
		end
		else begin                                         // a delimiter ends a word or an address
			if (st == ADDRESS) begin
				if (nd != 0) begin next <= acc[7:0]; st <= NORMAL; end
				else if (din == 8'h0a) st <= NORMAL;
			end
			else if (nd == 3) begin we <= 1'b1; addr <= next; word <= acc; next <= next + 1'd1; end
			acc <= 0; nd <= 0;
			if (din == "#" || din == ";") st <= COMMENT;
			else if (din == "@") st <= ADDRESS;
		end
	end
end

// ---- HALT NEXT 0 0, timed in instruction cycles like the emulator's typeKeys(..., BOOT) ----
// phase 0: idle; 1: boot wait (30 000); 2/4/6/8: key 0-3 held (8 000); 3/5/7/9: gap (8 000)
reg  [3:0] ph = 4'd0;
reg [14:0] cnt;
reg        busy1 = 1'b0;
always @(posedge clk) begin
	busy1 <= busy;
	if (reset || busy) ph <= 4'd0;
	else if (busy1) begin ph <= 4'd1; cnt <= 0; end        // load finished: the CPU starts now
	else if (ph != 0 && executed) begin
		if (cnt == (ph == 4'd1 ? 15'd29999 : 15'd7999)) begin
			cnt <= 0;
			ph  <= ph == 4'd9 ? 4'd0 : ph + 1'd1;
		end
		else cnt <= cnt + 1'd1;
	end
end
// keys: HALT (column 5, row 1) = bit 21, NEXT (column 4, row 3) = bit 19, 0 = bit 0
assign keys = ph == 4'd2 ? 24'd1 << 21 : ph == 4'd4 ? 24'd1 << 19 : (ph == 4'd6 || ph == 4'd8) ? 24'd1 : 24'd0;

endmodule
