# 修复 mmx 出图「JPEG 内容误标 .png」：扫描指定目录，FFD8FF 头的 .png 重编码为真 PNG。
# 用法：pwsh -File tools/fix_jpeg_png.ps1
$dirs = @(
  'D:\mydev\games\羊羊自走棋\assets\style_anchor\mmx_probe',
  'D:\mydev\games\羊羊自走棋\anchor_review'
)
Add-Type -AssemblyName System.Drawing
$fixed = 0
foreach ($d in $dirs) {
  if (-not (Test-Path -LiteralPath $d)) { continue }
  Get-ChildItem -LiteralPath $d -Filter *.png -File | ForEach-Object {
    $b = [IO.File]::ReadAllBytes($_.FullName)
    if ($b.Length -ge 3 -and $b[0] -eq 0xFF -and $b[1] -eq 0xD8 -and $b[2] -eq 0xFF) {
      $ms = New-Object IO.MemoryStream(,$b)
      $img = [System.Drawing.Image]::FromStream($ms)
      $out = New-Object IO.MemoryStream
      $img.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
      $img.Dispose(); $ms.Dispose()
      [IO.File]::WriteAllBytes($_.FullName, $out.ToArray())
      $out.Dispose()
      $fixed++
      Write-Output ("FIXED {0}" -f $_.Name)
    }
  }
}
Write-Output ("TOTAL FIXED: {0}" -f $fixed)