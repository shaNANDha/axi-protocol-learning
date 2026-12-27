module axi_counter(
    input s_axi_aclk,
    input s_axi_aresetn,

    input [31:0] s_axi_awaddr,
    input s_axi_awvalid,
    output wire s_axi_awready,

    input [31:0] s_axi_wdata,
    input [3:0] s_axi_wstrb,
    input s_axi_wvalid,
    output wire s_axi_wready,

    output reg [1:0] s_axi_bresp,
    output reg s_axi_bvalid,
    input s_axi_bready,

    input [31:0] s_axi_araddr,
    input s_axi_arvalid,
    output wire s_axi_arready,

    input s_axi_rready,
    output reg [31:0] s_axi_rdata,
    output reg [1:0] s_axi_rresp,
    output reg s_axi_rvalid
);
//Internal regs 
reg [31:0] awaddr_reg;
reg [31:0] wdata_reg;
reg [3:0] wstrb_reg;

reg ctrl_enable;
reg sw_reset_pulse;

wire [31:0] count_value;

//Flags
reg aw_captured;
reg w_captured;

assign s_axi_awready = !aw_captured && !s_axi_bvalid;
assign s_axi_wready  = !w_captured  && !s_axi_bvalid;
assign s_axi_arready = !s_axi_rvalid; // only one read address is accepted until resp is taken 

//Handshake
wire s_axi_awhandshake;
assign s_axi_awhandshake = s_axi_awvalid && s_axi_awready;

wire s_axi_whandshake;
assign s_axi_whandshake = s_axi_wvalid && s_axi_wready;

wire s_axi_bhandshake;
assign s_axi_bhandshake = s_axi_bvalid && s_axi_bready;

wire s_axi_arhandshake;
assign s_axi_arhandshake = s_axi_arvalid && s_axi_arready;

wire s_axi_rhandshake;
assign s_axi_rhandshake = s_axi_rvalid && s_axi_rready;

counter_core_lite counter_inst(
    .clk(s_axi_aclk),
    .resetn(s_axi_aresetn),
    .enable(ctrl_enable),
    .sw_reset(sw_reset_pulse),
    .count(count_value)
);

always @ (posedge s_axi_aclk) begin
    if(!s_axi_aresetn) begin
        awaddr_reg  <= 32'b0;
        wdata_reg   <= 32'b0;
        wstrb_reg   <= 4'b0;

        aw_captured <= 0;
        w_captured <= 0;

        s_axi_bresp <= 2'b00;
        s_axi_bvalid <= 0;
        s_axi_rdata <= 0;
        s_axi_rresp <= 0;
        s_axi_rvalid <= 0;

        ctrl_enable <= 0;
        sw_reset_pulse <= 0;
    end
    
    else begin
        sw_reset_pulse <= 0; // default: pulse lasts 1 cc
        //write transaction
        //Address capture
        if(s_axi_awhandshake) begin
            awaddr_reg <= s_axi_awaddr;
            aw_captured <= 1'b1;
        end
        
        //Data capture
        if(s_axi_whandshake) begin
            wdata_reg <= s_axi_wdata;
            wstrb_reg <= s_axi_wstrb;
            w_captured <= 1'b1;
        end
        //Both captured no resp pending
        if(s_axi_bhandshake) begin
            s_axi_bvalid <= 0;
            aw_captured <= 0;
            w_captured <= 0;
        end
        else if (aw_captured && w_captured && !s_axi_bvalid) begin
            if(awaddr_reg == 32'h0000_0004) begin
                if(wstrb_reg[0]) begin
                    ctrl_enable <= wdata_reg[0];
                    sw_reset_pulse <= wdata_reg[1];
                end
                s_axi_bresp <= 2'b00; // OKAY resp
        end
            else begin
                s_axi_bresp <= 2'b11; //DECERR
            end
            s_axi_bvalid <= 1'b1;
        end
        
        //Read Transaction
        if(s_axi_arhandshake) begin
            if(s_axi_araddr == 32'h0000_0000) begin //0x00 - counter value
                s_axi_rdata <= count_value;
                s_axi_rresp <= 2'b00; //OKAY
            end
            else if(s_axi_araddr == 32'h0000_0004) begin // 0x04 - CTRL
                s_axi_rdata <= {31'b0, ctrl_enable}; // ctrl reg : see whether ctr is enabled or not 
                s_axi_rresp <= 2'b00; //OKAY
            end
            else begin
                s_axi_rdata <= 32'b0;
                s_axi_rresp <= 2'b11; //DECERR : unsupported address
            end

            s_axi_rvalid <= 1'b1;
        end
        
        else if (s_axi_rhandshake) begin
            s_axi_rvalid <= 1'b0;
        end

    end

end
endmodule
