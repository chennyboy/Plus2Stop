# Synthetic warm patches, neutral ramps, foliage/sky and low-key texture.
# These stress the renderer; they cannot validate real portrait color.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$dir=(New-Item -Path local/charts -ItemType Directory -Force).FullName
$chart=[Drawing.Bitmap]::new(768,480)
$g=[Drawing.Graphics]::FromImage($chart)
try{
  $tones='482B20','69412F','8D5942','AC7054','C88664','DCA17E','E7B99D','F4D6BD'
  $color='1348AB','4C9ADF','27808D','407E30','DED448','E6701B','C63432','8E39AA'
  foreach($i in 0..7){
    foreach($row in 0..2){
      $base=[Drawing.ColorTranslator]::FromHtml('#'+$(if($row -eq 2){$color[$i]}else{$tones[$i]}))
      $gain=if($row -eq 1){.48}else{1}
      $brush=[Drawing.SolidBrush]::new([Drawing.Color]::FromArgb($base.R*$gain,$base.G*$gain,$base.B*$gain))
      $g.FillRectangle($brush,$i*96,$row*108,96,108);$brush.Dispose()
    }
  }
  foreach($x in 0..767){
    $v=[int](255*$x/767);$pen=[Drawing.Pen]::new([Drawing.Color]::FromArgb($v,$v,$v))
    $g.DrawLine($pen,$x,324,$x,479);$pen.Dispose()
  }
  $chart.Save("$dir/patches.png",[Drawing.Imaging.ImageFormat]::Png)
  $src=[Drawing.Image]::FromFile((Get-Item samples/149324*.jpg).FullName)
  $matrix=[Drawing.Imaging.ColorMatrix]::new();$matrix.Matrix00=.22;$matrix.Matrix11=.31;$matrix.Matrix22=.45
  $attrs=[Drawing.Imaging.ImageAttributes]::new();$attrs.SetColorMatrix($matrix)
  $g.DrawImage($src,[Drawing.Rectangle]::new(0,0,768,480),0,0,$src.Width,$src.Height,[Drawing.GraphicsUnit]::Pixel,$attrs)
  $attrs.Dispose();$src.Dispose()
  $g.FillEllipse([Drawing.Brushes]::WhiteSmoke,516,26,39,39)
  foreach($i in 1..14){$g.FillEllipse([Drawing.Brushes]::OrangeRed,49*$i,(311+($i%3)*4),5,3)}
  $chart.Save("$dir/low-key.png",[Drawing.Imaging.ImageFormat]::Png)
}finally{$chart.Dispose();$g.Dispose()}
