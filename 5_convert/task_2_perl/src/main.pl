use strict;
use warnings;
use utf8;
use Fcntl qw(O_WRONLY O_CREAT O_EXCL);

my @fields = qw(Event Site Date Round White Black Result);
sub csv_field {
    my ($v) = @_;
    $v //= '';
    if ($v =~ /[",\r\n]/) { $v =~ s/"/""/g; return '"' . $v . '"'; }
    return $v;
}
sub parse_pgn {
    my ($path) = @_;
    open my $in, '<:raw:encoding(UTF-8)', $path or die "Cannot read $path: $!\n";
    my (@games, %tags);
    my $in_moves = 0;
    my $line_no = 0;
    while (my $line = <$in>) {
        ++$line_no;
        $line =~ s/\A\x{FEFF}// if $line_no == 1;
        $line =~ s/\r?\n\z//;
        next if $line =~ /\A\s*\z/;
        if ($line =~ /\A\s*\[([A-Za-z0-9_]+)\s+"((?:[^"\\]|\\["\\])*)"\s*\]\s*\z/) {
            my ($key, $value) = ($1, $2);
            if ($in_moves) { push @games, { %tags }; %tags = (); $in_moves = 0; }
            die "Duplicate tag at line $line_no\n" if exists $tags{$key};
            $value =~ s/\\(["\\])/$1/g;
            $tags{$key} = $value;
        } elsif ($line =~ /\A\s*\[/) {
            die "Invalid tag at line $line_no\n";
        } else {
            die "Movetext without headers at line $line_no\n" unless keys %tags;
            die "Comments/variations unsupported at line $line_no\n" if $line =~ /[{}();]/;
            $in_moves = 1;
        }
    }
    close $in or die "Read error: $!\n";
    push @games, { %tags } if keys %tags;
    return @games;
}

eval {
    die "Usage: perl src/main.pl input.pgn output.csv\n" unless @ARGV == 2;
    my @games = parse_pgn($ARGV[0]);
    sysopen my $out, $ARGV[1], O_WRONLY | O_CREAT | O_EXCL or die "Cannot create $ARGV[1]: $!\n";
    binmode $out, ':raw:encoding(UTF-8)' or die "Cannot set encoding: $!\n";
    print {$out} join(',', @fields), "\r\n" or die "Write error: $!\n";
    for my $game (@games) {
        print {$out} join(',', map { csv_field($game->{$_}) } @fields), "\r\n" or die "Write error: $!\n";
    }
    close $out or die "Write error: $!\n";
    print 'Converted games: ', scalar @games, "\n";
    1;
} or do { print STDERR "Error: $@"; exit 1; };
