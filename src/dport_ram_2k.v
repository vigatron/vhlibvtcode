// ===========================================================================
// DPORT_RAM_2K — двухпортовая синхронная память 512 x 32 бита (2 КБ).
//
// Стандарт: Verilog-2005 (IEEE 1364-2005).
//
// Назначение:
//   * хранение Huffman Tree, одно слово = один узел {layer, up, right, left};
//   * порт A (левый) — запись узлов от hufftbl;
//   * порт B (правый) — чтение готового дерева из TOP;
//   * запись по фронту clk при we_x=1, синхронное чтение 1 такт.
//
// Поведение при одновременной записи и чтении одного адреса на одном порту:
// read-old (rdata получает старое содержимое адреса). Одновременное
// обращение портов A и B к одному адресу не используется (доступ строго
// последовательный, см. описание hufftbl и TOP);
// поведение в этом случае не фиксируется. Сброс/инициализация содержимого
// не требуются.
// ===========================================================================
module DPORT_RAM_2K #(
    parameter ADDR_W = 9,      // 512 слов
    parameter DATA_W = 32
)(
    input  wire              clk,
    // порт A (левый, hufftbl)
    input  wire              we_a,
    input  wire [ADDR_W-1:0] addr_a,
    input  wire [DATA_W-1:0] wdata_a,
    output reg  [DATA_W-1:0] rdata_a,
    // порт B (правый, TOP)
    input  wire              we_b,
    input  wire [ADDR_W-1:0] addr_b,
    input  wire [DATA_W-1:0] wdata_b,
    output reg  [DATA_W-1:0] rdata_b
);

    localparam DEPTH = (1 << ADDR_W);

    reg [DATA_W-1:0] mem [0:DEPTH-1];

    always @(posedge clk) begin
        if (we_a) begin
            mem[addr_a] <= wdata_a;
        end
        if (we_b) begin
            mem[addr_b] <= wdata_b;
        end
        rdata_a <= mem[addr_a];
        rdata_b <= mem[addr_b];
    end

endmodule
