`timescale 1ns/1ps
module tb_axi_full_counter;
 reg clk=0; always #5 clk=~clk;
 reg resetn=0;
 reg [3:0] awid=0; reg [31:0] awaddr=0; reg [7:0] awlen=0; reg [2:0] awsize=2; reg [1:0] awburst=1; reg awvalid=0; wire awready;
 reg [31:0] wdata=0; reg [3:0] wstrb=15; reg wlast=1; reg wvalid=0; wire wready;
 reg bready=0; wire [3:0] bid; wire [1:0] bresp; wire bvalid;
 reg [3:0] arid=0; reg [31:0] araddr=0; reg [7:0] arlen=0; reg [2:0] arsize=2; reg [1:0] arburst=1; reg arvalid=0; wire arready;
 reg rready=0; wire [3:0] rid; wire [31:0] rdata; wire [1:0] rresp; wire rlast,rvalid;
 integer checks=0;

 axi_full_counter dut(
  .s_axi_aclk(clk),.s_axi_aresetn(resetn),
  .s_axi_awid(awid),.s_axi_awaddr(awaddr),.s_axi_awlen(awlen),.s_axi_awsize(awsize),.s_axi_awburst(awburst),.s_axi_awvalid(awvalid),.s_axi_awready(awready),
  .s_axi_wdata(wdata),.s_axi_wstrb(wstrb),.s_axi_wlast(wlast),.s_axi_wvalid(wvalid),.s_axi_wready(wready),
  .s_axi_bready(bready),.s_axi_bid(bid),.s_axi_bresp(bresp),.s_axi_bvalid(bvalid),
  .s_axi_arid(arid),.s_axi_araddr(araddr),.s_axi_arlen(arlen),.s_axi_arsize(arsize),.s_axi_arburst(arburst),.s_axi_arvalid(arvalid),.s_axi_arready(arready),
  .s_axi_rready(rready),.s_axi_rid(rid),.s_axi_rdata(rdata),.s_axi_rresp(rresp),.s_axi_rlast(rlast),.s_axi_rvalid(rvalid)
 );

 task tick; begin @(posedge clk); #1; end endtask

 task wr;
  input [31:0] a,d0,d1;
  input [7:0] len;
  input [2:0] size;
  input [1:0] burst;
  input [3:0] id,st0,st1;
  input l0,l1;
  input [1:0] er;
  begin
   @(negedge clk); awaddr=a; awlen=len; awsize=size; awburst=burst; awid=id; awvalid=1;
   while(!awready) tick;
   tick;
   @(negedge clk); awvalid=0;

   wdata=d0; wstrb=st0; wlast=l0; wvalid=1;
   while(!wready) tick;
   tick;

   if(len!=0) begin
    @(negedge clk); wdata=d1; wstrb=st1; wlast=l1;
    while(!wready) tick;
    tick;
   end

   @(negedge clk); wvalid=0;
   wait(bvalid); #1;
   if(bid!==id || bresp!==er)
    $fatal(1,"BRESP fail id=%h resp=%b expected=%b",bid,bresp,er);

   checks=checks+1;
   bready=1; tick;
   @(negedge clk); bready=0;
  end
 endtask

 task rd;
  input [31:0] a,ed;
  input [7:0] len;
  input [2:0] size;
  input [1:0] burst,eresp;
  input [3:0] id;
  input elast;
  begin
   @(negedge clk); araddr=a; arlen=len; arsize=size; arburst=burst; arid=id; arvalid=1; rready=0;
   while(!arready) tick;
   tick;
   @(negedge clk); arvalid=0;
   wait(rvalid); #1;

   if(rid!==id || rdata!==ed || rresp!==eresp || rlast!==elast)
    $fatal(1,"R fail id=%h data=%h resp=%b last=%b expected=%h/%b/%b",rid,rdata,rresp,rlast,ed,eresp,elast);

   checks=checks+1;
   rready=1; tick;
   @(negedge clk); rready=0;
  end
 endtask

 task rd_two;
  input [3:0] id;
  input [31:0] d0,d1;
  begin
   @(negedge clk); araddr=0; arlen=1; arsize=2; arburst=1; arid=id; arvalid=1; rready=0;
   while(!arready) tick;
   tick;
   @(negedge clk); arvalid=0;
   wait(rvalid); #1;

   if(rid!==id || rdata!==d0 || rresp!==0 || rlast!==0)
    $fatal(1,"R burst first beat mismatch");
   checks=checks+1;

   rready=1; tick;
   @(negedge clk); rready=0; #1;

   if(!rvalid || rid!==id || rdata!==d1 || rresp!==0 || rlast!==1)
    $fatal(1,"R burst second beat mismatch");
   checks=checks+1;

   rready=1; tick;
   @(negedge clk); rready=0;
  end
 endtask

 task rd_stall;
  reg [31:0] held;
  integer i;
  begin
   @(negedge clk); araddr=0; arlen=0; arsize=2; arburst=1; arid=4'hE; arvalid=1; rready=0;
   while(!arready) tick;
   tick;
   @(negedge clk); arvalid=0;
   wait(rvalid); #1;
   held=rdata;

   for(i=0;i<4;i=i+1) begin
    tick;
    if(!rvalid || rdata!==held || rid!==4'hE || !rlast)
     $fatal(1,"R stall changed payload");
   end

   @(negedge clk); rready=1; tick;
   @(negedge clk); rready=0;
   checks=checks+1;
   $display("PASS: R stall stable");
  end
 endtask

 task wr_early_last;
  begin
   // AWLEN=1 expects two beats, but WLAST arrives on beat 0.
   @(negedge clk); awaddr=0; awlen=1; awsize=2; awburst=1; awid=4'hB; awvalid=1;
   while(!awready) tick;
   tick;
   @(negedge clk); awvalid=0;

   wdata=32'hFFFFFFFF; wstrb=15; wlast=1; wvalid=1;
   while(!wready) tick;
   tick;
   @(negedge clk); wvalid=0;

   wait(bvalid); #1;
   if(bid!==4'hB || bresp!==2'b10)
    $fatal(1,"Early WLAST should return SLVERR");

   checks=checks+1;
   bready=1; tick;
   @(negedge clk); bready=0;
  end
 endtask

 initial begin
  repeat(3) tick;
  resetn=1;
  tick;

  // Full-word load and partial-byte merge.
  wr(0,32'h12345678,0,0,2,1,4'h1,15,15,1,1,0);
  rd(0,32'h12345678,0,2,1,0,4'h2,1);
  wr(0,32'h0000AA00,0,0,2,1,4'h3,4'b0010,15,1,1,0);
  rd(0,32'h1234AA78,0,2,1,0,4'h4,1);

  // Valid two-beat write and matching read.
  wr(0,32'h89ABCDEF,0,1,2,1,4'h5,15,15,0,1,0);
  rd_two(4'h6,32'h89ABCDEF,0);

  // Enable, increment, disable, and read control register.
  wr(4,1,0,0,2,1,4'h7,15,15,1,1,0);
  repeat(3) tick;
  wr(4,0,0,0,2,1,4'h8,15,15,1,1,0);
  rd(4,0,0,2,1,0,4'h9,1);

  // Software reset.
  wr(4,2,0,0,2,1,4'hA,15,15,1,1,0);
  repeat(3) tick;
  wr(4,0,0,0,2,1,4'hB,15,15,1,1,0);
  rd(0,0,0,2,1,0,4'hC,1);

  // Invalid write requests: size, burst type, alignment, and 4 KB crossing.
  wr(0,32'hDEADBEEF,0,0,1,1,4'hD,15,15,1,1,2);
  rd(0,0,0,2,1,0,4'hE,1);
  wr(4,1,0,0,2,0,4'h1,15,15,1,1,2);
  rd(4,0,0,2,1,0,4'h2,1);
  wr(2,32'hFEEDFACE,0,0,2,1,4'h3,15,15,1,1,2);
  rd(0,0,0,2,1,0,4'h4,1);
  wr(32'h00000FFC,1,2,1,2,1,4'h5,15,15,0,1,2);

  // Burst ending exactly at the 4 KB boundary is allowed.
  wr(32'h00000FF8,1,2,1,2,1,4'hC,15,15,0,1,0);

  // Invalid read requests: size, burst type, alignment, and 4 KB crossing.
  rd(0,0,0,1,1,2,4'h6,1);
  rd(0,0,0,2,0,2,4'h7,1);
  rd(2,0,0,2,1,2,4'h8,1);
  rd(32'hFFC,0,1,2,1,2,4'h9,1);

  // WLAST errors and RREADY backpressure.
  wr(32'h100,0,0,0,2,1,4'hA,15,15,0,1,2);
  wr_early_last();
  rd_stall();

  $display("PASS: %0d checks completed",checks);
  $finish;
 end

 initial begin
  #50000;
  $fatal(1,"timeout");
 end
endmodule