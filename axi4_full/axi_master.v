
module axi4_master (
    input wire         ACLK,
    input wire         ARESETN,

    // User command signals
    input wire         start_write,
    input wire         start_read,
    input wire [31:0]  address,
    input wire [31:0]  write_data,

    output wire        busy,
    output wire        done,
    output reg [31:0]  read_data,

    // Write address channel
    output reg [31:0]  M_AXI_AWADDR,
    output reg [7:0]   M_AXI_AWLEN,
    output reg [2:0]   M_AXI_AWSIZE,
    output reg [1:0]   M_AXI_AWBURST,
    output reg         M_AXI_AWVALID,
    input wire         M_AXI_AWREADY,

    // Write data channel
    output reg [31:0]  M_AXI_WDATA,
    output reg [3:0]   M_AXI_WSTRB,
    output reg         M_AXI_WLAST,
    output reg         M_AXI_WVALID,
    input wire         M_AXI_WREADY,

    // Write response channel
    input wire [1:0]   M_AXI_BRESP,
    input wire         M_AXI_BVALID,
    output reg         M_AXI_BREADY,

    // Read address channel
    output reg [31:0]  M_AXI_ARADDR,
    output reg [7:0]   M_AXI_ARLEN,
    output reg [2:0]   M_AXI_ARSIZE,
    output reg [1:0]   M_AXI_ARBURST,
    output reg         M_AXI_ARVALID,
    input wire         M_AXI_ARREADY,

    // Read data channel
    input wire [31:0]  M_AXI_RDATA,
    input wire [1:0]   M_AXI_RRESP,
    input wire         M_AXI_RLAST,
    input wire         M_AXI_RVALID,
    output reg         M_AXI_RREADY
);

// ------------------------------------------------
// Status signals
// ------------------------------------------------

reg write_busy;
reg write_done;

reg read_busy;
reg read_done;

// busy and done are common signals for both FSMs
assign busy = write_busy | read_busy;
assign done = write_done | read_done;


// ------------------------------------------------
// Write FSM states
// ------------------------------------------------

localparam W_IDLE = 2'b00;
localparam W_ADDR = 2'b01;
localparam W_DATA = 2'b10;
localparam W_RESP = 2'b11;

reg [1:0] write_state;


// ------------------------------------------------
// Write FSM
// ------------------------------------------------

always @(posedge ACLK) begin

    if (!ARESETN) begin

        write_state   <= W_IDLE;

        M_AXI_AWVALID <= 1'b0;
        M_AXI_WVALID  <= 1'b0;
        M_AXI_BREADY  <= 1'b0;

        M_AXI_AWADDR  <= 32'b0;
        M_AXI_AWLEN   <= 8'd0;
        M_AXI_AWSIZE  <= 3'b010;
        M_AXI_AWBURST <= 2'b01;

        M_AXI_WDATA   <= 32'b0;
        M_AXI_WSTRB   <= 4'b1111;
        M_AXI_WLAST   <= 1'b1;

        write_busy    <= 1'b0;
        write_done    <= 1'b0;

    end
    else begin

        // done is high for only one clock cycle
        write_done <= 1'b0;

        case (write_state)

            // Wait for a write command
            W_IDLE: begin

                M_AXI_AWVALID <= 1'b0;
                M_AXI_WVALID  <= 1'b0;
                M_AXI_BREADY  <= 1'b0;

                // Start write only when read is not active
                if (start_write && !read_busy) begin

                    // Save the address and data
                    M_AXI_AWADDR  <= address;
                    M_AXI_AWLEN   <= 8'd0;
                    M_AXI_AWSIZE  <= 3'b010;
                    M_AXI_AWBURST <= 2'b01;

                    M_AXI_WDATA   <= write_data;
                    M_AXI_WSTRB   <= 4'b1111;
                    M_AXI_WLAST   <= 1'b1;

                    // Start sending the address
                    M_AXI_AWVALID <= 1'b1;

                    write_busy   <= 1'b1;
                    write_state  <= W_ADDR;

                end
            end

            // Send write address
            W_ADDR: begin

                // Address transfer happens when VALID and READY are high
                if (M_AXI_AWVALID && M_AXI_AWREADY) begin

                    M_AXI_AWVALID <= 1'b0;
                    M_AXI_WVALID  <= 1'b1;

                    write_state   <= W_DATA;

                end
            end

            // Send write data
            W_DATA: begin

                if (M_AXI_WVALID && M_AXI_WREADY) begin

                    M_AXI_WVALID <= 1'b0;
                    M_AXI_BREADY <= 1'b1;

                    write_state  <= W_RESP;

                end
            end

            // Wait for write response from slave
            W_RESP: begin

                if (M_AXI_BVALID && M_AXI_BREADY) begin

                    M_AXI_BREADY <= 1'b0;

                    write_busy   <= 1'b0;
                    write_done   <= 1'b1;

                    write_state  <= W_IDLE;

                end
            end

            default: begin
                write_state <= W_IDLE;
            end

        endcase
    end
end


// ------------------------------------------------
// Read FSM states
// ------------------------------------------------

localparam R_IDLE = 2'b00;
localparam R_ADDR = 2'b01;
localparam R_DATA = 2'b10;

reg [1:0] read_state;


// ------------------------------------------------
// Read FSM
// ------------------------------------------------

always @(posedge ACLK) begin

    if (!ARESETN) begin

        read_state    <= R_IDLE;

        M_AXI_ARVALID <= 1'b0;
        M_AXI_RREADY  <= 1'b0;

        M_AXI_ARADDR  <= 32'b0;
        M_AXI_ARLEN   <= 8'd0;
        M_AXI_ARSIZE  <= 3'b010;
        M_AXI_ARBURST <= 2'b01;

        read_data     <= 32'b0;

        read_busy     <= 1'b0;
        read_done     <= 1'b0;

    end
    else begin

        // done is high for only one clock cycle
        read_done <= 1'b0;

        case (read_state)

            // Wait for a read command
            R_IDLE: begin

                M_AXI_ARVALID <= 1'b0;
                M_AXI_RREADY  <= 1'b0;

                // Write has priority if both commands arrive together
                if (start_read && !write_busy && !start_write) begin

                    // Save the read address
                    M_AXI_ARADDR  <= address;
                    M_AXI_ARLEN   <= 8'd0;
                    M_AXI_ARSIZE  <= 3'b010;
                    M_AXI_ARBURST <= 2'b01;

                    M_AXI_ARVALID <= 1'b1;

                    read_busy     <= 1'b1;
                    read_state    <= R_ADDR;

                end
            end

            // Send read address
            R_ADDR: begin

                if (M_AXI_ARVALID && M_AXI_ARREADY) begin

                    M_AXI_ARVALID <= 1'b0;
                    M_AXI_RREADY  <= 1'b1;

                    read_state    <= R_DATA;

                end
            end

            // Receive read data
            R_DATA: begin

                // Single-beat read must have RLAST high
                if (M_AXI_RVALID && M_AXI_RREADY && M_AXI_RLAST) begin

                    read_data    <= M_AXI_RDATA;
                    M_AXI_RREADY <= 1'b0;

                    read_busy    <= 1'b0;
                    read_done    <= 1'b1;

                    read_state   <= R_IDLE;

                end
            end

            default: begin
                read_state <= R_IDLE;
            end

        endcase
    end
end

endmodule
