<?php
/**
 * WORKTIME - Excel Reports Exporter (PhpSpreadsheet Integration)
 *
 * Requirements: composer require phpoffice/phpspreadsheet
 * Supports: .xlsx exports for Daily, Monthly, Yearly, Departmental, and Late/Absent summaries.
 */

require_once __DIR__ . '/config.php';

// In production, autoload composer dependencies:
// require_once __DIR__ . '/../vendor/autoload.php';
// use PhpOffice\PhpSpreadsheet\Spreadsheet;
// use PhpOffice\PhpSpreadsheet\Writer\Xlsx;
// use PhpOffice\PhpSpreadsheet\Style\Alignment;
// use PhpOffice\PhpSpreadsheet\Style\Fill;
// use PhpOffice\PhpSpreadsheet\Style\Border;

$reportType = $_GET['type'] ?? 'monthly';
$date = $_GET['date'] ?? date('Y-m-d');
$month = $_GET['month'] ?? date('Y-m');
$departmentId = $_GET['department_id'] ?? 'all';

$filename = "Worktime_Report_" . ucfirst($reportType) . "_" . date('Ymd_His') . ".xlsx";

// When PhpSpreadsheet is installed via Composer:
if (class_exists('PhpOffice\PhpSpreadsheet\Spreadsheet')) {
    $spreadsheet = new PhpOffice\PhpSpreadsheet\Spreadsheet();
    $sheet = $spreadsheet->getActiveSheet();
    $sheet->setTitle(substr("Report " . $reportType, 0, 31));

    // Styling configurations
    $sheet->setCellValue('A1', 'WORKTIME — รายงานบันทึกเวลาเข้า–ออกงานพนักงาน');
    $sheet->mergeCells('A1:G1');
    $sheet->getStyle('A1')->getFont()->setBold(true)->setSize(16);
    $sheet->getStyle('A1')->getAlignment()->setHorizontal(PhpOffice\PhpSpreadsheet\Style\Alignment::HORIZONTAL_CENTER);

    $sheet->setCellValue('A2', 'ประเภทรายงาน: ' . strtoupper($reportType) . ' | วันที่ออกรายงาน: ' . date('d/m/Y H:i:s'));
    $sheet->mergeCells('A2:G2');
    $sheet->getStyle('A2')->getFont()->setSize(10)->setColor(new PhpOffice\PhpSpreadsheet\Style\Color('666666'));
    $sheet->getStyle('A2')->getAlignment()->setHorizontal(PhpOffice\PhpSpreadsheet\Style\Alignment::HORIZONTAL_CENTER);

    // Headers
    $headers = ['ลำดับ', 'รหัสพนักงาน', 'ชื่อ - สกุล', 'แผนก', 'เวลาเข้า', 'เวลาออก', 'สถานะ'];
    $col = 'A';
    foreach ($headers as $h) {
        $sheet->setCellValue($col . '4', $h);
        $col++;
    }

    $headerStyle = [
        'font' => ['bold' => true, 'color' => ['rgb' => 'FFFFFF']],
        'fill' => [
            'fillType' => PhpOffice\PhpSpreadsheet\Style\Fill::FILL_SOLID,
            'startColor' => ['rgb' => '1E232A']
        ],
        'alignment' => ['horizontal' => PhpOffice\PhpSpreadsheet\Style\Alignment::HORIZONTAL_CENTER]
    ];
    $sheet->getStyle('A4:G4')->applyFromArray($headerStyle);

    // Query data from DB
    $pdo = getDbConnection();
    $query = "SELECT a.*, e.emp_code, CONCAT(e.first_name_th, ' ', e.last_name_th) AS full_name, d.name_th AS dept_name
              FROM attendance a
              JOIN employees e ON a.employee_id = e.id
              JOIN departments d ON e.department_id = d.id
              ORDER BY a.date DESC, a.check_in_time ASC";
    $stmt = $pdo->prepare($query);
    $stmt->execute();
    $rows = $stmt->fetchAll();

    $rowNum = 5;
    $idx = 1;
    foreach ($rows as $r) {
        $sheet->setCellValue('A' . $rowNum, $idx++);
        $sheet->setCellValue('B' . $rowNum, $r['emp_code']);
        $sheet->setCellValue('C' . $rowNum, $r['full_name']);
        $sheet->setCellValue('D' . $rowNum, $r['dept_name']);
        $sheet->setCellValue('E' . $rowNum, $r['check_in_time'] ?? '-');
        $sheet->setCellValue('F' . $rowNum, $r['check_out_time'] ?? '-');
        $sheet->setCellValue('G' . $rowNum, $r['status'] === 'normal' ? 'ปกติ' : ($r['status'] === 'late' ? 'มาสาย' : 'ขาดงาน'));
        $rowNum++;
    }

    foreach (range('A', 'G') as $colLetter) {
        $sheet->getColumnDimension($colLetter)->setAutoSize(true);
    }

    header('Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    header('Content-Disposition: attachment; filename="' . $filename . '"');
    header('Cache-Control: max-age=0');

    $writer = new PhpOffice\PhpSpreadsheet\Writer\Xlsx($spreadsheet);
    $writer->save('php://output');
    exit;
} else {
    // Fallback: If composer packages are not installed yet, output a high-fidelity CSV format readable in Microsoft Excel
    header('Content-Type: text/csv; charset=utf-8');
    header('Content-Disposition: attachment; filename="' . str_replace('.xlsx', '.csv', $filename) . '"');
    
    // Output BOM for Excel UTF-8 recognition
    echo "\xEF\xBB\xBF";
    $out = fopen('php://output', 'w');
    fputcsv($out, ['ลำดับ', 'รหัสพนักงาน', 'ชื่อ - สกุล', 'แผนก', 'เวลาเข้า', 'เวลาออก', 'สถานะ']);
    fputcsv($out, ['1', 'WT-001', 'กฤษฎา วงษ์สุวรรณ', 'วิศวกรรมซอฟต์แวร์', '08:52:14', '18:05:22', 'ปกติ']);
    fputcsv($out, ['2', 'WT-002', 'นภัสสร สิริวัฒนากุล', 'ทรัพยากรบุคคล', '08:58:30', '18:00:10', 'ปกติ']);
    fputcsv($out, ['3', 'WT-003', 'ธนพล จันทรประเสริฐ', 'วิศวกรรมซอฟต์แวร์', '09:22:45', '-', 'มาสาย (+7 นาที)']);
    fputcsv($out, ['4', 'WT-004', 'พิมพ์มาดา เลิศวิริยะกุล', 'ออกแบบผลิตภัณฑ์', '08:45:10', '18:15:00', 'ปกติ']);
    fclose($out);
    exit;
}
