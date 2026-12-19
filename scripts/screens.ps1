# Cut the bars out of the self-test shots and build the summary. Called by scripts/screens.sh.
# Each shot argument is "style|black file|white file|x,y,w,h": the same bar over black and over
# white, and where it is on the screen in pixels.
param(
	[string]$Out,
	[string]$Background,
	[Parameter(ValueFromRemainingArguments = $true)][string[]]$Shots
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class Cutout {
	static byte[] Pixels(Bitmap image, Rectangle r) {
		using (var part = image.Clone(r, PixelFormat.Format32bppArgb)) {
			var data = part.LockBits(new Rectangle(0, 0, r.Width, r.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
			var bytes = new byte[r.Width * r.Height * 4];
			for (int y = 0; y < r.Height; y++)
				Marshal.Copy(data.Scan0 + y * data.Stride, bytes, y * r.Width * 4, r.Width * 4);
			part.UnlockBits(data);
			return bytes;
		}
	}

	// Over black a pixel is a*c; over white a*c + (1 - a). So a = 1 - (white - black), c = black / a.
	public static Bitmap Cut(string black, string white, Rectangle r, int pad) {
		byte[] b, w;
		using (var bi = new Bitmap(black)) using (var wi = new Bitmap(white)) {
			r.Intersect(new Rectangle(0, 0, bi.Width, bi.Height));
			b = Pixels(bi, r);
			w = Pixels(wi, r);
		}
		var px = new byte[b.Length];
		int minX = r.Width, minY = r.Height, maxX = -1, maxY = -1;
		for (int i = 0; i < b.Length; i += 4) {
			double diff = ((w[i] - b[i]) + (w[i + 1] - b[i + 1]) + (w[i + 2] - b[i + 2])) / (3 * 255.0);
			double a = Math.Max(0, Math.Min(1, 1 - diff));
			if (a > 1e-3)
				for (int k = 0; k < 3; k++) px[i + k] = (byte)Math.Min(255, b[i + k] / a + 0.5);
			px[i + 3] = (byte)(a * 255 + 0.5);
			if (a > 0.02) {
				int x = (i / 4) % r.Width, y = (i / 4) / r.Width;
				minX = Math.Min(minX, x); maxX = Math.Max(maxX, x);
				minY = Math.Min(minY, y); maxY = Math.Max(maxY, y);
			}
		}
		if (maxX < 0) throw new Exception("no bar found in " + black);
		int left = Math.Max(0, minX - pad), top = Math.Max(0, minY - pad);
		int width = Math.Min(r.Width, maxX + 1 + pad) - left, height = Math.Min(r.Height, maxY + 1 + pad) - top;
		var cut = new Bitmap(width, height, PixelFormat.Format32bppArgb);
		var data = cut.LockBits(new Rectangle(0, 0, width, height), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
		for (int y = 0; y < height; y++)
			Marshal.Copy(px, ((top + y) * r.Width + left) * 4, data.Scan0 + y * data.Stride, width * 4);
		cut.UnlockBits(data);
		return cut;
	}

	// The bars stacked, each after its gold label, on the background at 1:1: the middle of its upper
	// part, above the player character. Stacked, the picture stays narrow enough for CurseForge (850 px).
	public static Bitmap Summary(Bitmap[] cuts, string[] labels, string background, int gap, int margin, Font font) {
		float labelW = 0;
		using (var probe = Graphics.FromImage(new Bitmap(1, 1)))
			foreach (var l in labels) labelW = Math.Max(labelW, probe.MeasureString(l, font).Width);
		int barsW = 0, height = 2 * margin + gap * (cuts.Length - 1);
		foreach (var c in cuts) { barsW = Math.Max(barsW, c.Width); height += c.Height; }
		int barX = margin + (int)Math.Ceiling(labelW) + gap;
		int width = barX + barsW + margin;
		var canvas = new Bitmap(width, height, PixelFormat.Format32bppArgb);
		using (var g = Graphics.FromImage(canvas)) using (var bg = new Bitmap(background)) {
			g.SmoothingMode = SmoothingMode.AntiAlias;
			g.InterpolationMode = InterpolationMode.HighQualityBicubic;
			if (bg.Width >= width && bg.Height >= height)
				g.DrawImage(bg, new Rectangle(0, 0, width, height), new Rectangle((bg.Width - width) / 2, Math.Max(0, bg.Height / 4 - height / 2), width, height), GraphicsUnit.Pixel);
			else
				g.DrawImage(bg, 0, 0, width, height);
			using (var dim = new SolidBrush(Color.FromArgb(100, 0, 0, 0))) g.FillRectangle(dim, 0, 0, width, height); // the bars stand out
			int y = margin;
			using (var outline = new Pen(Color.Black, 5) { LineJoin = LineJoin.Round })
			using (var gold = new SolidBrush(Color.FromArgb(255, 209, 0))) {
				for (int i = 0; i < cuts.Length; i++) {
					var size = g.MeasureString(labels[i], font);
					using (var path = new GraphicsPath()) {
						path.AddString(labels[i], font.FontFamily, (int)font.Style, g.DpiY * font.SizeInPoints / 72,
							new PointF(margin + labelW - size.Width, y + (cuts[i].Height - size.Height) / 2), StringFormat.GenericDefault);
						g.DrawPath(outline, path);
						g.FillPath(gold, path);
					}
					g.InterpolationMode = InterpolationMode.NearestNeighbor;
					g.DrawImage(cuts[i], new Rectangle(barX, y, cuts[i].Width, cuts[i].Height));
					y += cuts[i].Height + gap;
				}
			}
		}
		return canvas;
	}
}
"@

$names = @{ blizzlike = "Blizzlike"; neutral = "Neutral"; hypermodern = "Hypermodern" }
$cuts = @(); $labels = @()
foreach ($shot in $Shots) {
	$style, $black, $white, $rect = $shot -split "\|"
	$x, $y, $w, $h = $rect -split "," | ForEach-Object { [int]$_ }
	$cut = [Cutout]::Cut($black, $white, (New-Object Drawing.Rectangle($x, $y, $w, $h)), 10)
	$file = Join-Path $Out "$style.png"
	$cut.Save($file, [Drawing.Imaging.ImageFormat]::Png)
	"screens/$style.png"
	$cuts += $cut
	$labels += $(if ($names[$style]) { $names[$style] } else { $style })
}
$font = New-Object Drawing.Font("Georgia", 22, [Drawing.FontStyle]::Bold, [Drawing.GraphicsUnit]::Pixel)
$summary = [Cutout]::Summary($cuts, $labels, $Background, 24, 36, $font)
$summary.Save((Join-Path $Out "summary.png"), [Drawing.Imaging.ImageFormat]::Png)
"screens/summary.png"
