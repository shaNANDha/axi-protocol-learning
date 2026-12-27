module mini_axi(
    input clk,rst ,
    input [7:0] awaddr,
    input awvalid,awready,
    input [31:0] wdata,
    input [3:0] wstrb,
    input wvalid,wready,

    output reg [7:0] awaddr_reg,
    output reg [31:0] wdata_reg,
    output reg [3:0] wstrb_reg,
    output reg aw_received , w_received 

);

always @(posedge clk) begin
    if(rst) begin
        awaddr_reg <= 8'b0;
        wdata_reg <= 32'b0;
        wstrb_reg <= 4'b0;
        aw_received <= 0;
        w_received <= 0;
    end
    else begin
    if (awvalid && awready) begin
        awaddr_reg <= awaddr;
        aw_received <= 1'b1;
    end
    if (wvalid && wready) begin
        wdata_reg <= wdata;
        wstrb_reg <= wstrb;
        w_received <= 1'b1;
    end
    end

end
endmodule
        
