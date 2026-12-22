param(
    [Parameter(Mandatory=$true)][string]$Action,
    [string]$InputPath,
    [string]$InputPath2,
    [string]$OutputPath,
    [int]$X = 0,
    [int]$Y = 0,
    [int]$W = 0,
    [int]$H = 0,
    [int]$Feather = 6,
    [int]$Scale = 1,
    [string[]]$Inputs,
    [string[]]$Labels,
    [int]$Cols = 2,
    [int]$TargetW = 0,
    [int]$TargetH = 0,
    [int]$Overlap = 0,
    [int]$GridCols = 2,
    [int]$GridRows = 2,
    [int]$DiffThreshold = 18
)

Add-Type -AssemblyName System.Drawing

$csharp = @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;

public static class ImgOps {
    public static int[] VerifyDiffOutsideBbox(string basePath, string compPath, int bx, int by, int bw, int bh) {
        using (var b1 = new Bitmap(basePath))
        using (var b2 = new Bitmap(compPath)) {
            if (b1.Width != b2.Width || b1.Height != b2.Height) {
                throw new Exception("Dimension mismatch: " + b1.Width + "x" + b1.Height + " vs " + b2.Width + "x" + b2.Height);
            }
            int w = b1.Width, h = b1.Height;
            var d1 = b1.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            var d2 = b2.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            try {
                int len = w * h * 4;
                byte[] buf1 = new byte[len];
                byte[] buf2 = new byte[len];
                Marshal.Copy(d1.Scan0, buf1, 0, len);
                Marshal.Copy(d2.Scan0, buf2, 0, len);

                int outsideChanged = 0;
                int insideChanged = 0;
                int maxOutsideDelta = 0;
                int totalOutside = 0;
                int totalInside = 0;

                for (int y = 0; y < h; y++) {
                    bool inY = (y >= by && y < by + bh);
                    for (int x = 0; x < w; x++) {
                        bool inside = inY && (x >= bx && x < bx + bw);
                        int idx = (y * w + x) * 4;
                        int db = Math.Abs(buf1[idx] - buf2[idx]);
                        int dg = Math.Abs(buf1[idx + 1] - buf2[idx + 1]);
                        int dr = Math.Abs(buf1[idx + 2] - buf2[idx + 2]);
                        int maxd = Math.Max(dr, Math.Max(dg, db));
                        if (inside) {
                            totalInside++;
                            if (maxd > 0) insideChanged++;
                        } else {
                            totalOutside++;
                            if (maxd > 0) {
                                outsideChanged++;
                                if (maxd > maxOutsideDelta) maxOutsideDelta = maxd;
                            }
                        }
                    }
                }
                return new int[] { w, h, totalOutside, outsideChanged, maxOutsideDelta, totalInside, insideChanged };
            } finally {
                b1.UnlockBits(d1);
                b2.UnlockBits(d2);
            }
        }
    }

    // Composites a patch (either same size as bbox or resized to bbox) into basePath strictly inside [bx, by, bw, bh]
    // with feathered border alpha so pixels outside bbox remain 100% bit-identical to basePath.
    public static void CompositePatchStrict(string basePath, string patchPath, string outPath, int bx, int by, int bw, int bh, int feather) {
        using (var baseImg = new Bitmap(basePath))
        using (var rawPatch = new Bitmap(patchPath))
        using (var outImg = new Bitmap(baseImg.Width, baseImg.Height, PixelFormat.Format32bppArgb)) {
            int w = baseImg.Width, h = baseImg.Height;
            var dBase = baseImg.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            byte[] bOut = new byte[w * h * 4];
            try {
                Marshal.Copy(dBase.Scan0, bOut, 0, bOut.Length);
            } finally {
                baseImg.UnlockBits(dBase);
            }
            using (var patch = new Bitmap(bw, bh, PixelFormat.Format32bppArgb)) {
                using (var g = Graphics.FromImage(patch)) {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.DrawImage(rawPatch, 0, 0, bw, bh);
                }
                var dOut = outImg.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
                var dPatch = patch.LockBits(new Rectangle(0, 0, bw, bh), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                try {
                    byte[] bPatch = new byte[bw * bh * 4];
                    Marshal.Copy(dPatch.Scan0, bPatch, 0, bPatch.Length);

                    for (int py = 0; py < bh; py++) {
                        int ty = by + py;
                        if (ty < 0 || ty >= h) continue;
                        double wy = 1.0;
                        if (feather > 0) {
                            int distY = Math.Min(py, bh - 1 - py);
                            if (distY < feather) wy = (distY + 0.5) / feather;
                        }
                        for (int px = 0; px < bw; px++) {
                            int tx = bx + px;
                            if (tx < 0 || tx >= w) continue;
                            double wx = 1.0;
                            if (feather > 0) {
                                int distX = Math.Min(px, bw - 1 - px);
                                if (distX < feather) wx = (distX + 0.5) / feather;
                            }
                            int pIdx = (py * bw + px) * 4;
                            int oIdx = (ty * w + tx) * 4;
                            double patchAlpha = (bPatch[pIdx + 3] / 255.0) * Math.Min(wx, wy);
                            double inv = 1.0 - patchAlpha;
                            bOut[oIdx]     = (byte)Math.Round(bPatch[pIdx]     * patchAlpha + bOut[oIdx]     * inv);
                            bOut[oIdx + 1] = (byte)Math.Round(bPatch[pIdx + 1] * patchAlpha + bOut[oIdx + 1] * inv);
                            bOut[oIdx + 2] = (byte)Math.Round(bPatch[pIdx + 2] * patchAlpha + bOut[oIdx + 2] * inv);
                            bOut[oIdx + 3] = 255;
                        }
                    }
                    Marshal.Copy(bOut, 0, dOut.Scan0, bOut.Length);
                } finally {
                    outImg.UnlockBits(dOut);
                    patch.UnlockBits(dPatch);
                }
            }
            outImg.Save(outPath, ImageFormat.Png);
        }
    }

    // Extracts a transparent RGBA protagonist asset by computing soft diff between clean crop and variant crop
    public static void ExtractTransparentVariant(string cleanCropPath, string variantCropPath, string outRgbaPath, int threshold) {
        using (var cRaw = new Bitmap(cleanCropPath))
        using (var vRaw = new Bitmap(variantCropPath)) {
            int w = cRaw.Width, h = cRaw.Height;
            using (var vResized = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
                using (var g = Graphics.FromImage(vResized)) {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.DrawImage(vRaw, 0, 0, w, h);
                }
                using (var outImg = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
                    var dc = cRaw.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                    var dv = vResized.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                    var dout = outImg.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
                    try {
                        int len = w * h * 4;
                        byte[] bc = new byte[len];
                        byte[] bv = new byte[len];
                        byte[] bo = new byte[len];
                        Marshal.Copy(dc.Scan0, bc, 0, len);
                        Marshal.Copy(dv.Scan0, bv, 0, len);

                        for (int i = 0; i < len; i += 4) {
                            int db = Math.Abs(bc[i] - bv[i]);
                            int dg = Math.Abs(bc[i + 1] - bv[i + 1]);
                            int dr = Math.Abs(bc[i + 2] - bv[i + 2]);
                            double dist = Math.Sqrt(dr * dr + dg * dg + db * db);
                            byte alpha = 0;
                            if (dist >= threshold * 2.0) alpha = 255;
                            else if (dist > threshold * 0.5) {
                                double t = (dist - threshold * 0.5) / (threshold * 1.5);
                                alpha = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(t * 255.0)));
                            }
                            bo[i] = bv[i];
                            bo[i + 1] = bv[i + 1];
                            bo[i + 2] = bv[i + 2];
                            bo[i + 3] = alpha;
                        }
                        Marshal.Copy(bo, 0, dout.Scan0, len);
                    } finally {
                        cRaw.UnlockBits(dc);
                        vResized.UnlockBits(dv);
                        outImg.UnlockBits(dout);
                    }
                    outImg.Save(outRgbaPath, ImageFormat.Png);
                }
            }
        }
    }

    // Stitches a grid of overlapping tiles into a single high-resolution canvas using smooth linear blending in overlaps
    public static void StitchTiles(string[] tilePaths, int[] tileXs, int[] tileYs, int[] tileWs, int[] tileHs, int canvasW, int canvasH, int feather, string outPath) {
        double[] accR = new double[canvasW * canvasH];
        double[] accG = new double[canvasW * canvasH];
        double[] accB = new double[canvasW * canvasH];
        double[] accW = new double[canvasW * canvasH];

        for (int t = 0; t < tilePaths.Length; t++) {
            int tx = tileXs[t], ty = tileYs[t], tw = tileWs[t], th = tileHs[t];
            using (var raw = new Bitmap(tilePaths[t]))
            using (var tile = new Bitmap(tw, th, PixelFormat.Format32bppArgb)) {
                using (var g = Graphics.FromImage(tile)) {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.DrawImage(raw, 0, 0, tw, th);
                }
                var dt = tile.LockBits(new Rectangle(0, 0, tw, th), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                try {
                    byte[] bt = new byte[tw * th * 4];
                    Marshal.Copy(dt.Scan0, bt, 0, bt.Length);
                    for (int py = 0; py < th; py++) {
                        int cy = ty + py;
                        if (cy < 0 || cy >= canvasH) continue;
                        double wy = 1.0;
                        if (ty > 0 && py < feather) wy = Math.Min(wy, (py + 1.0) / (feather + 1.0));
                        if (ty + th < canvasH && (th - 1 - py) < feather) wy = Math.Min(wy, (th - py) / (feather + 1.0));
                        for (int px = 0; px < tw; px++) {
                            int cx = tx + px;
                            if (cx < 0 || cx >= canvasW) continue;
                            double wx = 1.0;
                            if (tx > 0 && px < feather) wx = Math.Min(wx, (px + 1.0) / (feather + 1.0));
                            if (tx + tw < canvasW && (tw - 1 - px) < feather) wx = Math.Min(wx, (tw - px) / (feather + 1.0));
                            double w = Math.Max(0.0001, wx * wy);
                            int pIdx = (py * tw + px) * 4;
                            int cIdx = cy * canvasW + cx;
                            accB[cIdx] += bt[pIdx] * w;
                            accG[cIdx] += bt[pIdx + 1] * w;
                            accR[cIdx] += bt[pIdx + 2] * w;
                            accW[cIdx] += w;
                        }
                    }
                } finally {
                    tile.UnlockBits(dt);
                }
            }
        }

        using (var outImg = new Bitmap(canvasW, canvasH, PixelFormat.Format32bppArgb)) {
            var dout = outImg.LockBits(new Rectangle(0, 0, canvasW, canvasH), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            try {
                byte[] bo = new byte[canvasW * canvasH * 4];
                for (int i = 0; i < canvasW * canvasH; i++) {
                    double w = accW[i] > 0 ? accW[i] : 1.0;
                    int idx = i * 4;
                    bo[idx]     = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(accB[i] / w)));
                    bo[idx + 1] = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(accG[i] / w)));
                    bo[idx + 2] = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(accR[i] / w)));
                    bo[idx + 3] = 255;
                }
                Marshal.Copy(bo, 0, dout.Scan0, bo.Length);
            } finally {
                outImg.UnlockBits(dout);
            }
            outImg.Save(outPath, ImageFormat.Png);
        }
    }
}
"@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Drawing

switch ($Action) {
    "info" {
        $img = [System.Drawing.Image]::FromFile($InputPath)
        $ratio = [Math]::Round($img.Width / $img.Height, 3)
        Write-Output "File: $InputPath | Width: $($img.Width) | Height: $($img.Height) | Aspect: $ratio"
        $img.Dispose()
    }
    "crop" {
        $src = [System.Drawing.Bitmap]::FromFile($InputPath)
        $outW = $W * $Scale
        $outH = $H * $Scale
        $dst = New-Object System.Drawing.Bitmap($outW, $outH)
        $g = [System.Drawing.Graphics]::FromImage($dst)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $srcRect = New-Object System.Drawing.Rectangle($X, $Y, $W, $H)
        $dstRect = New-Object System.Drawing.Rectangle(0, 0, $outW, $outH)
        $g.DrawImage($src, $dstRect, $srcRect, [System.Drawing.GraphicsUnit]::Pixel)
        $dst.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $dst.Dispose(); $src.Dispose()
        Write-Output "Saved crop ($outW x $outH) to $OutputPath"
    }
    "composite-patch" {
        [ImgOps]::CompositePatchStrict($InputPath, $InputPath2, $OutputPath, $X, $Y, $W, $H, $Feather)
        Write-Output "Composited strict patch [$X,$Y,$W,$H] (feather=$Feather) -> $OutputPath"
    }
    "extract-rgba" {
        [ImgOps]::ExtractTransparentVariant($InputPath, $InputPath2, $OutputPath, $DiffThreshold)
        Write-Output "Extracted transparent RGBA variant (threshold=$DiffThreshold) -> $OutputPath"
    }
    "verify-diff" {
        $res = [ImgOps]::VerifyDiffOutsideBbox($InputPath, $InputPath2, $X, $Y, $W, $H)
        Write-Output "Dimensions: $($res[0])x$($res[1]) | Outside BBox Pixels: $($res[2]) | Outside Changed: $($res[3]) | Max Outside RGB Delta: $($res[4]) | Inside BBox Pixels: $($res[5]) | Inside Changed: $($res[6])"
    }
    "grid" {
        $bitmaps = @()
        foreach ($p in $Inputs) { $bitmaps += [System.Drawing.Bitmap]::FromFile($p) }
        $cellW = ($bitmaps | Measure-Object -Property Width -Maximum).Maximum
        $cellH = ($bitmaps | Measure-Object -Property Height -Maximum).Maximum
        $pad = 16
        $labelH = 34
        $rows = [int][Math]::Ceiling($bitmaps.Count / $Cols)
        $totalW = [int]($Cols * ($cellW + $pad) + $pad)
        $totalH = [int]($rows * ($cellH + $labelH + $pad) + $pad)
        $canvas = New-Object System.Drawing.Bitmap($totalW, $totalH)
        $g = [System.Drawing.Graphics]::FromImage($canvas)
        $g.Clear([System.Drawing.Color]::FromArgb(248, 245, 238))
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
        $font = New-Object System.Drawing.Font("Segoe UI", 14, [System.Drawing.FontStyle]::Bold)
        $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(40, 35, 30))
        $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(190, 180, 165), 2)

        for ($i = 0; $i -lt $bitmaps.Count; $i++) {
            $c = $i % $Cols
            $r = [Math]::Floor($i / $Cols)
            $dx = $pad + $c * ($cellW + $pad)
            $dy = $pad + $r * ($cellH + $labelH + $pad)
            $lbl = if ($Labels -and $i -lt $Labels.Count) { $Labels[$i] } else { [System.IO.Path]::GetFileNameWithoutExtension($Inputs[$i]) }
            $g.DrawString($lbl, $font, $brush, $dx, $dy + 4)
            $g.DrawImage($bitmaps[$i], $dx, $dy + $labelH, $cellW, $cellH)
            $g.DrawRectangle($pen, $dx, $dy + $labelH, $cellW, $cellH)
        }
        $canvas.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
        foreach ($b in $bitmaps) { $b.Dispose() }
        $font.Dispose(); $brush.Dispose(); $pen.Dispose(); $g.Dispose(); $canvas.Dispose()
        Write-Output "Saved comparison grid ($totalW x $totalH) -> $OutputPath"
    }
    "stitch-tiles" {
        # Expects GridCols x GridRows tiles with given TargetW x TargetH and Overlap px
        $tileW = [Math]::Ceiling(($TargetW + ($GridCols - 1) * $Overlap) / $GridCols)
        $tileH = [Math]::Ceiling(($TargetH + ($GridRows - 1) * $Overlap) / $GridRows)
        $xs = @(); $ys = @(); $ws = @(); $hs = @()
        for ($r = 0; $r -lt $GridRows; $r++) {
            for ($c = 0; $c -lt $GridCols; $c++) {
                $tx = if ($c -eq $GridCols - 1) { $TargetW - $tileW } else { $c * ($tileW - $Overlap) }
                $ty = if ($r -eq $GridRows - 1) { $TargetH - $tileH } else { $r * ($tileH - $Overlap) }
                $xs += [int]$tx; $ys += [int]$ty; $ws += [int]$tileW; $hs += [int]$tileH
            }
        }
        [ImgOps]::StitchTiles($Inputs, $xs, $ys, $ws, $hs, $TargetW, $TargetH, $Feather, $OutputPath)
        Write-Output "Stitched $($Inputs.Count) tiles into ${TargetW}x${TargetH} -> $OutputPath"
    }
}
