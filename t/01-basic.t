use 5.016;
use strict;
use warnings;
use Test::More;
use Test::Alien;
use File::Spec ();
use File::Temp qw(tempdir);

use Alien::PJRT;

alien_ok 'Alien::PJRT';

like(Alien::PJRT->cflags, qr/-I/, 'cflags returns -I include flag');

my $xs = <<'EOF';
#include "EXTERN.h"
#include "perl.h"
#include "XSUB.h"
#include "pjrt_c_api.h"

MODULE = TA_MODULE PACKAGE = TA_MODULE

int pjrt_major(class)
    const char *class
  CODE:
    (void)class;
    RETVAL = PJRT_API_MAJOR;
  OUTPUT:
    RETVAL

int pjrt_minor(class)
    const char *class
  CODE:
    (void)class;
    RETVAL = PJRT_API_MINOR;
  OUTPUT:
    RETVAL
EOF

xs_ok $xs, with_subtest {
    my ($module) = @_;
    is($module->pjrt_major, 0, 'PJRT_API_MAJOR == 0');
    cmp_ok($module->pjrt_minor, '>=', 50, 'PJRT_API_MINOR >= 50');
};

# Test Inline() helper
my $inline = Alien::PJRT->Inline('C');
is(ref $inline, 'HASH', 'Inline(C) returns hashref');
like($inline->{AUTO_INCLUDE}, qr/pjrt_c_api\.h/, 'Inline AUTO_INCLUDE includes pjrt_c_api.h');

# Test ALIEN_PJRT_INCLUDE_DIR override (valid and fail-closed invalid)
{
    my $dir = tempdir(CLEANUP => 1);
    my $hdr = File::Spec->catfile($dir, 'pjrt_c_api.h');
    open my $fh, '>', $hdr or die $!;
    print {$fh} "/* dummy */\n";
    close $fh;

    local $ENV{ALIEN_PJRT_INCLUDE_DIR} = $dir;
    like(Alien::PJRT->cflags, qr/\Q$dir\E/, 'ALIEN_PJRT_INCLUDE_DIR valid override');

    local $ENV{ALIEN_PJRT_INCLUDE_DIR} = File::Spec->catdir($dir, 'nonexistent');
    eval { Alien::PJRT->cflags };
    like($@, qr/does not contain pjrt_c_api\.h/, 'ALIEN_PJRT_INCLUDE_DIR fails closed on invalid dir');
}

# Test plugin_path() and list_plugins()
{
    my $dir = tempdir(CLEANUP => 1);
    my $ext = $^O eq 'MSWin32' ? '.dll' : ($^O eq 'darwin' ? '.dylib' : '.so');
    my $cpu_so = File::Spec->catfile($dir, "pjrt_c_api_cpu_plugin$ext");
    my $gpu_so = File::Spec->catfile($dir, "pjrt_c_api_gpu_plugin$ext");
    for my $f ($cpu_so, $gpu_so) {
        open my $fh, '>', $f or die $!;
        close $fh;
    }

    local $ENV{PJRT_PLUGIN_PATH} = $dir;
    local $ENV{ALIEN_PJRT_PLUGIN_PATH};
    delete $ENV{ALIEN_PJRT_PLUGIN_PATH};

    is(Alien::PJRT->plugin_path('cpu'), $cpu_so, 'plugin_path(cpu) finds cpu plugin');
    is(Alien::PJRT->plugin_path('cuda'), $gpu_so, 'plugin_path(cuda) falls back to gpu plugin');
    is(Alien::PJRT->plugin_path('auto'), $gpu_so, 'plugin_path(auto) prefers cuda over cpu');

    my $list = Alien::PJRT->list_plugins;
    is($list->{cpu}, $cpu_so, 'list_plugins includes cpu');
    is($list->{cuda}, $gpu_so, 'list_plugins includes cuda');
    is($list->{rocm}, $gpu_so, 'list_plugins includes rocm for gpu plugin');

    # Explicit ALIEN_PJRT_PLUGIN_PATH override
    local $ENV{ALIEN_PJRT_PLUGIN_PATH} = $cpu_so;
    is(Alien::PJRT->plugin_path('auto'), $cpu_so, 'ALIEN_PJRT_PLUGIN_PATH overrides auto');
    is(Alien::PJRT->plugin_path('cpu'),  $cpu_so, 'ALIEN_PJRT_PLUGIN_PATH matches cpu');

    # Fail closed on nonexistent ALIEN_PJRT_PLUGIN_PATH
    local $ENV{ALIEN_PJRT_PLUGIN_PATH} = File::Spec->catfile($dir, 'missing.so');
    eval { Alien::PJRT->plugin_path('auto') };
    like($@, qr/does not exist/, 'plugin_path fails closed on nonexistent ALIEN_PJRT_PLUGIN_PATH');
    eval { Alien::PJRT->list_plugins };
    like($@, qr/does not exist/, 'list_plugins fails closed on nonexistent ALIEN_PJRT_PLUGIN_PATH');
}

done_testing;
