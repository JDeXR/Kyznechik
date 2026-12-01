// ============================================================================
// avalon_mm_intf.sv  --  интерфейс Avalon-MM для регистрового блока PeakRDL
//
// СОБСТВЕННАЯ ВЕРСИЯ Claude: файл от преподавателя не выдан. Набор сигналов
// получен из сгенерированного kuznechik_regs.sv (всё, что блок читает и
// пишет через avalon.*). Если преподаватель даст свой avalon_mm_intf.sv,
// его можно подставить вместо этого файла: имена сигналов и модпорт agent
// должны совпадать, параметры (ширины) на работу блока не влияют.
//
// ВАЖНО про адрес: регистровый блок использует address как СЛОВНЫЙ адрес
// (cpuif_addr = {address, 2'b0}), т.е. byte_addr = address * 4. Карта занимает
// 0x54 байт = 21 слово, поэтому по умолчанию ADDR_WIDTH = 5 (регистровый блок
// требует не меньше 5 бит). DATA_WIDTH обязан быть 32.
//
// Направления:
//   host  (ведущий, Nios или тестбенч): read, write, address, writedata,
//         byteenable - выходы; waitrequest, readdatavalid, writeresponsevalid,
//         readdata, response - входы
//   agent (ведомый, регистровый блок): наоборот
// Коды response: 2'b00 OKAY, 2'b10 SLVERR (регистровый блок отвечает OKAY).
//
// Поведение блока (по сгенерированному коду):
//   - запись: принимается, если waitrequest = 0; writeresponsevalid = 1 в том
//     же такте. waitrequest у записи бывает 1 такт после чтения;
//   - чтение: waitrequest у чтения всегда 0; readdatavalid и readdata
//     приходят на СЛЕДУЮЩИЙ такт после принятия запроса.
// ============================================================================
interface avalon_mm_intf #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 5
);

    logic                    read;
    logic                    write;
    logic                    waitrequest;
    logic                    readdatavalid;
    logic                    writeresponsevalid;
    logic [ADDR_WIDTH-1:0]   address;
    logic [DATA_WIDTH-1:0]   writedata;
    logic [DATA_WIDTH/8-1:0] byteenable;
    logic [DATA_WIDTH-1:0]   readdata;
    logic [1:0]              response;

    modport host (
        output read, write, address, writedata, byteenable,
        input  waitrequest, readdatavalid, writeresponsevalid, readdata, response
    );

    modport agent (
        input  read, write, address, writedata, byteenable,
        output waitrequest, readdatavalid, writeresponsevalid, readdata, response
    );

endinterface
