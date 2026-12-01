param([string]$OutputDirectory = $PSScriptRoot)
Add-Type -AssemblyName System.Drawing.Common

function Color([string]$Hex) {
    [Drawing.Color]::FromArgb(255, [Convert]::ToInt32($Hex.Substring(0, 2), 16), [Convert]::ToInt32($Hex.Substring(2, 2), 16), [Convert]::ToInt32($Hex.Substring(4, 2), 16))
}

function Polygon($Canvas, [string]$Hex, [Drawing.PointF[]]$Points) {
    $brush = [Drawing.SolidBrush]::new((Color $Hex))
    try { $Canvas.FillPolygon($brush, $Points) } finally { $brush.Dispose() }
}

function Point([double]$X, [double]$Y, [double]$Z = 0) {
    [Drawing.PointF]::new($originX + ($X - $Y) * $scaleX, $originY + ($X + $Y) * $scaleY - $Z * $scaleZ)
}

function Block($Canvas, [double]$X, [double]$Y, [double]$Width, [double]$Depth, [double]$Height, [string[]]$Palette, [bool]$Windows = $false) {
    $right = $X + $Width
    $back = $Y + $Depth
    Polygon $Canvas $Palette[1] @((Point $X $back), (Point $right $back), (Point $right $back $Height), (Point $X $back $Height))
    Polygon $Canvas $Palette[2] @((Point $right $Y), (Point $right $back), (Point $right $back $Height), (Point $right $Y $Height))
    Polygon $Canvas $Palette[0] @((Point $X $Y $Height), (Point $right $Y $Height), (Point $right $back $Height), (Point $X $back $Height))
    if (!$Windows) { return }
    for ($z = 0.34; $z -lt $Height - 0.24; $z += 0.32) {
        for ($offset = 0.17; $offset -lt $Width - 0.15; $offset += 0.29) {
            $left = $X + $offset
            Polygon $Canvas 'F4DFB5' @((Point $left $back $z), (Point ($left + 0.12) $back $z), (Point ($left + 0.12) $back ($z + 0.11)), (Point $left $back ($z + 0.11)))
        }
        for ($offset = 0.15; $offset -lt $Depth - 0.15; $offset += 0.28) {
            $left = $Y + $offset
            Polygon $Canvas 'ADCCC1' @((Point $right $left $z), (Point $right ($left + 0.11) $z), (Point $right ($left + 0.11) ($z + 0.11)), (Point $right $left ($z + 0.11)))
        }
    }
}

function Text($Canvas, [string]$Value, [single]$Size, [string]$Hex, [single]$X, [single]$Y, [Drawing.FontStyle]$Style) {
    $font = [Drawing.Font]::new('Segoe UI', $Size, $Style, [Drawing.GraphicsUnit]::Pixel)
    $brush = [Drawing.SolidBrush]::new((Color $Hex))
    try { $Canvas.DrawString($Value, $font, $brush, $X, $Y) } finally { $font.Dispose(); $brush.Dispose() }
}

function Draw-Scene([string]$FileName, [int]$Width, [int]$Height, [bool]$Square) {
    $bitmap = [Drawing.Bitmap]::new($Width, $Height)
    $canvas = [Drawing.Graphics]::FromImage($bitmap)
    try {
        $canvas.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $canvas.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $canvas.Clear((Color '142D34'))
        if ($Square) {
            $originX = 256; $originY = 287; $scaleX = 44; $scaleY = 28; $scaleZ = 55
        } else {
            $originX = 1340; $originY = 600; $scaleX = 106; $scaleY = 62; $scaleZ = 115
        }

        Block $canvas -2.55 -2.55 5.1 5.1 -0.24 @('27494C', '1D3C41', '12282E')
        Polygon $canvas '376163' @((Point -2.55 -2.55), (Point 2.55 -2.55), (Point 2.55 2.55), (Point -2.55 2.55))
        Polygon $canvas '223B41' @((Point -2.55 -0.22), (Point 2.55 -0.22), (Point 2.55 0.22), (Point -2.55 0.22))
        Polygon $canvas '223B41' @((Point -0.22 -2.55), (Point 0.22 -2.55), (Point 0.22 2.55), (Point -0.22 2.55))
        foreach ($step in @(-2.3, -1.74, -1.18, -0.62, 0.42, 0.98, 1.54, 2.1)) {
            Polygon $canvas 'BDD0BC' @((Point $step -0.016), (Point ($step + 0.21) -0.016), (Point ($step + 0.21) 0.016), (Point $step 0.016))
            Polygon $canvas 'BDD0BC' @((Point -0.016 $step), (Point 0.016 $step), (Point 0.016 ($step + 0.21)), (Point -0.016 ($step + 0.21)))
        }

        Block $canvas -2.05 -2.02 1.3 1.2 2.21 @('E8D7A8', 'B18954', '8F6945') $true
        Block $canvas -0.6 -2.21 0.31 0.4 0.31 @('8FAE76', '668D60', '466E55')
        Block $canvas -2.27 0.5 1.4 1.23 1.36 @('E3A284', 'BD765E', '875846') $true
        Block $canvas 0.56 -2.2 1.21 1.39 1.73 @('BDD6C1', '699C8E', '4F756D') $true
        Block $canvas -0.63 1.5 0.28 0.31 0.34 @('A4C188', '648B62', '4A6E55')
        Block $canvas 0.61 0.62 1.26 1.24 0.93 @('F0C98F', 'C48D55', '966E4B') $true
        Block $canvas 2.08 1.56 0.25 0.3 0.28 @('A1BE88', '6E935F', '52765A')

        if (!$Square) {
            $rule = [Drawing.SolidBrush]::new((Color 'E8BD79'))
            try { $canvas.FillRectangle($rule, 108, 274, 86, 6) } finally { $rule.Dispose() }
            Text $canvas 'City' 178 'F8ECD7' 82 307 Bold
            Text $canvas 'Foundry' 149 'F8ECD7' 82 477 Bold
            Text $canvas 'Build a city. Walk its streets.' 35 'B8CFCA' 107 677 Regular
        }
        $bitmap.Save((Join-Path $OutputDirectory $FileName), [Drawing.Imaging.ImageFormat]::Png)
    } finally { $canvas.Dispose(); $bitmap.Dispose() }
}

Draw-Scene 'icon.png' 512 512 $true
Draw-Scene 'thumbnail.png' 1920 1080 $false
