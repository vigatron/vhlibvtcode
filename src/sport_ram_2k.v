// ===========================================================================
// SPORT_RAM_2K — однопортовая синхронная память 512 x 32 бита (2 КБ).
//
// Стандарт: Verilog-2005 (IEEE 1364-2005).
//
// Назначение:
//   * рабочее хранилище/стек компонента autoenum;
//   * одна запись стека — 32 бита (idx, left, up, layer);
//   * синхронная запись по we=1 и синхронное чтение с латентностью 1 такт.
//
// Поведение при одновременной записи и чтении: read-old (rdata получает
// старое содержимое адреса). Компонент autoenum не опирается на это
// поведение и не смешивает чтение и запись в одном такте.
// Сброс/инициализация содержимого не требуются.
// ===========================================================================
module SPORT_RAM_2K #(
    parameter ADDR_W = 9,      // 512 слов
    parameter DATA_W = 32
)(
    input  wire              clk,
    input  wire              we,
    input  wire [ADDR_W-1:0] addr,
    input  wire [DATA_W-1:0] wdata,
    output reg  [DATA_W-1:0] rdata
);

    localparam DEPTH = (1 << ADDR_W);

    reg [DATA_W-1:0] mem [0:DEPTH-1];

    always @(posedge clk) begin
        if (we) begin
            mem[addr] <= wdata;
        end
        rdata <= mem[addr];
    end

endmodule
