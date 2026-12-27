module axi_full_counter(
    input s_axi_aclk,
    input s_axi_aresetn,

    // Write Address Channel
    input [3:0] s_axi_awid,
    input [31:0] s_axi_awaddr,
    input [7:0] s_axi_awlen,
    input [2:0] s_axi_awsize,
    input [1:0] s_axi_awburst,
    input s_axi_awvalid,
    output wire s_axi_awready,

    // Write Data Channel
    input [31:0] s_axi_wdata,
    input [3:0] s_axi_wstrb,
    input s_axi_wlast,
    input s_axi_wvalid,
    output wire s_axi_wready,

    // Write Response Channel
    input s_axi_bready,
    output reg [3:0] s_axi_bid,
    output reg [1:0] s_axi_bresp,
    output reg s_axi_bvalid,

    // Read Address Channel
    input [3:0] s_axi_arid,
    input [31:0] s_axi_araddr,
    input [7:0] s_axi_arlen,
    input [2:0] s_axi_arsize,
    input [1:0] s_axi_arburst,
    input s_axi_arvalid,
    output wire s_axi_arready,

    // Read Data Channel
    input s_axi_rready,
    output reg [3:0] s_axi_rid,
    output reg [31:0] s_axi_rdata,
    output reg [1:0] s_axi_rresp,
    output reg s_axi_rlast,
    output reg s_axi_rvalid
);

// Internal Registers

// Write address capture
reg [31:0] awaddr_reg;
reg [7:0]  awlen_reg;
reg [3:0]  awid_reg;
reg [2:0]  awsize_reg;
reg aw_size_error;
reg [1:0]  awburst_reg;
reg aw_burst_error;
reg aw_addr_error;
reg wlast_error;

// Read address capture
reg [31:0] araddr_reg;
reg [7:0]  arlen_reg;
reg [3:0]  arid_reg;
reg [2:0]  arsize_reg;
reg [1:0]  arburst_reg;

// Read burst tracking
reg [7:0]  read_beat_count;
reg [31:0] read_addr;
reg read_active;
reg ar_bad;

// Write burst tracking
reg [7:0]  beat_count;
reg [31:0] write_addr;

// Peripheral control registers
reg enable_reg;
reg sw_reset_reg;

// Counter core output
wire [31:0] core_count;
reg counter_load;
reg [31:0] counter_load_data;

// Flags
reg aw_captured;
reg aw_4kb_error;

// Ready Logic
assign s_axi_awready = !aw_captured && !s_axi_bvalid;

assign s_axi_wready = aw_captured && !s_axi_bvalid;

assign s_axi_arready = !read_active && !s_axi_rvalid; // prevents accepting a new read while a burst in progress

// Handshakes
wire awhandshake;
assign awhandshake = s_axi_awvalid && s_axi_awready;

wire whandshake;
assign whandshake = s_axi_wvalid && s_axi_wready;

wire bhandshake;
assign bhandshake = s_axi_bvalid && s_axi_bready;

wire arhandshake;
assign arhandshake = s_axi_arvalid && s_axi_arready;

wire rhandshake;
assign rhandshake = s_axi_rvalid && s_axi_rready;

// Counter Core Instance
counter_core counter_inst (
    .clk      (s_axi_aclk),
    .resetn   (s_axi_aresetn),
    .enable   (enable_reg),
    .sw_reset (sw_reset_reg),
    .load      (counter_load),
    .load_data (counter_load_data),
    .count    (core_count)
);
//Byte merge function
function [31:0] merge_bytes;
    input [31:0] old_word;
    input [31:0] new_word;
    input [3:0]  strobe;
    integer i;
    begin
        merge_bytes = old_word;
        for (i = 0; i < 4; i = i + 1) begin
            if (strobe[i])
                merge_bytes[i*8 +: 8] = new_word[i*8 +: 8];
        end
    end
endfunction

// 4kb Boundary 
function crosses_4kb;
    input [31:0] addr;
    input [7:0]  len;
    reg [12:0] burst_bytes;
    begin
        burst_bytes = ({5'b0, len} + 13'd1) << 2;
        crosses_4kb =
            ({1'b0, addr[11:0]} + burst_bytes) > 13'd4096;
    end
endfunction

// Write Channel Logic
always @(posedge s_axi_aclk) begin

    if (!s_axi_aresetn) begin

        aw_captured  <= 1'b0;
        beat_count   <= 8'b0;
        write_addr   <= 32'b0;
        wlast_error <= 1'b0;
        aw_size_error <= 1'b0;
        aw_burst_error <= 1'b0;
        aw_addr_error <= 1'b0;
        aw_4kb_error <= 1'b0;

        s_axi_bvalid <= 1'b0;
        s_axi_bid    <= 4'b0;
        s_axi_bresp  <= 2'b00;

        enable_reg   <= 1'b0;
        sw_reset_reg <= 1'b0;
        counter_load <= 1'b0;
        counter_load_data <= 32'b0;

    end

    else begin

        // SW reset pulse defaults to zero every clock
        sw_reset_reg <= 1'b0;
        counter_load <= 1'b0;

        // AW Channel: Capture address transaction
        if (awhandshake) begin

            awaddr_reg  <= s_axi_awaddr;
            awlen_reg   <= s_axi_awlen;
            awid_reg    <= s_axi_awid;
            awsize_reg  <= s_axi_awsize;
            awburst_reg <= s_axi_awburst;
            aw_size_error <= (s_axi_awsize != 3'd2);
            aw_burst_error <= (s_axi_awburst != 2'b01);
            aw_addr_error <= (s_axi_awaddr[1:0] != 2'b00);
            aw_4kb_error <= crosses_4kb(s_axi_awaddr, s_axi_awlen);

            write_addr  <= s_axi_awaddr;
            beat_count  <= 8'b0;

            aw_captured <= 1'b1;
            wlast_error <= 1'b0;

        end

        // W Channel: Process accepted data beat
        if (whandshake) begin

            if (s_axi_wlast != (beat_count == awlen_reg))
                wlast_error <= 1'b1;

            // Ignore register writes when AWSIZE is not 32 bits.
            if (!aw_size_error && !aw_burst_error && !aw_addr_error && !aw_4kb_error) begin
                if (write_addr == 32'h00000000) begin
                    counter_load_data <= merge_bytes(
                        core_count, s_axi_wdata, s_axi_wstrb
                    );
                    counter_load <= 1'b1;
                end
                else if (write_addr == 32'h00000004) begin
                    if (s_axi_wstrb[0]) begin
                        enable_reg   <= s_axi_wdata[0];
                        sw_reset_reg <= s_axi_wdata[1];
                    end
                end
            end

            // Complete the write using the expected AWLEN beat count.
            if (s_axi_wlast || (beat_count == awlen_reg)) begin
                aw_captured <= 1'b0;
                s_axi_bvalid <= 1'b1;
                s_axi_bid <= awid_reg;
                s_axi_bresp <=
                            (aw_size_error || aw_burst_error || aw_addr_error || aw_4kb_error || wlast_error || 
                            (s_axi_wlast != (beat_count == awlen_reg)))
                                ? 2'b10 : 2'b00;
            end
            else begin
                beat_count <= beat_count + 1'b1;
                write_addr <= write_addr + 32'd4;
            end
        end

        // B Channel: Response handshake
        if (bhandshake) begin
            s_axi_bvalid <= 1'b0;
        end
    end
end
//Read-data decoder
function [31:0] read_mux;
    input [31:0] addr;
    begin
        case (addr)
            32'h00000000: read_mux = core_count;
            32'h00000004: read_mux = {30'b0, sw_reset_reg, enable_reg};
            default:       read_mux = 32'b0;
        endcase
    end
endfunction
// AR bad
wire ar_bad_now =
            (s_axi_arsize != 3'd2) ||
            (s_axi_arburst != 2'b01) ||
            (s_axi_araddr[1:0] != 2'b00) ||
            crosses_4kb(s_axi_araddr, s_axi_arlen);

//Read Control Logic
always @(posedge s_axi_aclk) begin

    if(!s_axi_aresetn) begin
        araddr_reg <= 32'b0;
        arlen_reg <= 8'b0;
        arid_reg <= 4'b0;
        arsize_reg <= 3'b0;
        arburst_reg <= 2'b0;

        read_addr <= 32'b0;
        read_beat_count <= 8'b0;
        read_active <= 1'b0;
        ar_bad <= 1'b0;

        s_axi_rid <= 4'b0;
        s_axi_rdata <= 32'b0;
        s_axi_rresp <= 2'b0;
        s_axi_rlast <= 1'b0;
        s_axi_rvalid <= 1'b0;
    end

    else begin
        
        // AR Channel : Capture read request 
        if(arhandshake) begin

            araddr_reg <= s_axi_araddr;
            arlen_reg <= s_axi_arlen;
            arid_reg <= s_axi_arid;
            arsize_reg <= s_axi_arsize;
            arburst_reg <= s_axi_arburst;

            read_addr <= s_axi_araddr;
            read_beat_count <= 8'b0;
            read_active <= 1'b1;
            ar_bad <= ar_bad_now;

            // First read beat 
            s_axi_rid    <= s_axi_arid;
            s_axi_rdata  <= ar_bad_now ? 32'b0 : read_mux(s_axi_araddr);
            s_axi_rresp  <= ar_bad_now ? 2'b10 : 2'b00;
            s_axi_rlast  <= ar_bad_now || (s_axi_arlen == 8'b0);
            s_axi_rvalid <= 1'b1;
        end

        // R Channel: Master accepts a read beat 
        if(rhandshake) begin
            if(s_axi_rlast) begin
                s_axi_rvalid <= 1'b0;
                read_active <= 1'b0;
            end
            else begin
                read_beat_count <= read_beat_count + 1'b1;
                read_addr <= read_addr +32'd4;

                s_axi_rdata <= ar_bad ? 32'b0 : read_mux(read_addr + 32'd4);
                s_axi_rresp <= ar_bad ? 2'b10 : 2'b00;
                s_axi_rlast <= (read_beat_count + 1'b1 == arlen_reg);
                s_axi_rvalid <= 1'b1;
            end
        end
    end
end
endmodule