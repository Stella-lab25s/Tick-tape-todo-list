my $dir=shift;
my $data="";
for my $pair ("icp4 16","icp5 32","icp6 32\@2x","ic07 128","ic08 256","ic09 512","ic10 512\@2x"){
 my ($key,$size)=split / /,$pair;
 my ($n)=$size=~/(\d+)/;
 open my $f,"<","$dir/icon_${n}x$size.png" or die;
 local $/;my $png=<$f>;
 $data.=$key.pack("N",8+length($png)).$png;
}
print "icns",pack("N",8+length($data)),$data;
