import 'package:excel_plus/excel_plus.dart';

/// Applies the shared CODEX workbook presentation to an already populated sheet.
void writeCodexExcelSheet(
  Sheet sheet,
  List<String> headers,
  List<List<String>> rows,
  String tableName,
  List<double> columnWidths,
) {
  sheet.showGridLines = false;
  sheet.appendRow(headers.map((value) => TextCellValue(value)).toList());
  for (final row in rows) {
    sheet.appendRow(row.map((value) => TextCellValue(value)).toList());
  }

  final headerStyle = CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: ExcelColor.fromHexString('#07172D'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
    textWrapping: TextWrapping.WrapText,
  );
  final bodyBorder = Border(
    borderStyle: BorderStyle.Thin,
    borderColorHex: ExcelColor.fromHexString('#E5EAF2'),
  );

  for (var column = 0; column < headers.length; column++) {
    sheet.setColumnWidth(
      column,
      column < columnWidths.length ? columnWidths[column] : 24,
    );
    for (var row = 0; row <= rows.length; row++) {
      final cell = sheet.cell(CellIndex.indexByColumnRow(
        columnIndex: column,
        rowIndex: row,
      ));
      if (row == 0) {
        cell.cellStyle = headerStyle;
      } else {
        cell.cellStyle = CellStyle(
          fontSize: 10,
          fontColorHex: ExcelColor.fromHexString('#17263D'),
          backgroundColorHex: row.isEven
              ? ExcelColor.fromHexString('#F4F7FB')
              : ExcelColor.white,
          horizontalAlign: HorizontalAlign.Center,
          verticalAlign: VerticalAlign.Center,
          textWrapping: TextWrapping.WrapText,
          bottomBorder: bodyBorder,
        );
      }
    }
  }

  sheet.setRowHeight(0, 36);
  for (var row = 1; row <= rows.length; row++) {
    sheet.setRowHeight(row, 30);
  }
  sheet.freezePanes(rows: 1, columns: 1);
  if (rows.isNotEmpty) {
    sheet.addTable(ExcelTable(
      name: tableName,
      from: CellIndex.indexByString('A1'),
      to: CellIndex.indexByColumnRow(
        columnIndex: headers.length - 1,
        rowIndex: rows.length,
      ),
      style: TableStyle.medium2,
    ));
  } else {
    sheet.setAutoFilter(
      CellIndex.indexByString('A1'),
      CellIndex.indexByColumnRow(
        columnIndex: headers.length - 1,
        rowIndex: 0,
      ),
    );
  }
}
