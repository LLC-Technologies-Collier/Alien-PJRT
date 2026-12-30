package Alien::PJRT;

use 5.016;
use strict;
use warnings;
use parent 'Alien::Base';

use Carp qw(croak);
use File::Basename qw(basename);
use File::Spec ();

our $VERSION = '0.001';

my @AUTO_ORDER = qw(cuda rocm metal tpu cpu);

my %CANDIDATE_STEMS = (
    cpu   => ['pjrt_c_api_cpu_plugin'],
    cuda  => ['pjrt_c_api_cuda_plugin', 'pjrt_c_api_gpu_plugin'],
    rocm  => ['pjrt_c_api_rocm_plugin', 'pjrt_c_api_gpu_plugin'],
    metal => ['pjrt_c_api_metal_plugin'],
    tpu   => ['pjrt_c_api_tpu_plugin', 'libtpu'],
);

sub _plugin_ext {
    return '.dll'   if $^O eq 'MSWin32';
    return '.dylib' if $^O eq 'darwin';
    return '.so';
}

sub _quote_inc {
    my ($dir) = @_;
    return $dir =~ /\s/ ? qq{-I"$dir"} : "-I$dir";
}

sub _infer_backends {
    my ($path) = @_;
    my $base = lc(basename($path));
    return ('cpu')           if $base =~ /cpu/;
    return ('cuda')          if $base =~ /cuda/;
    return ('rocm')          if $base =~ /rocm/;
    return ('cuda', 'rocm')  if $base =~ /gpu/;
    return ('metal')         if $base =~ /metal/;
    return ('tpu')           if $base =~ /tpu/;
    return ();
}

sub _search_dirs {
    my @dirs;
    if (defined $ENV{PJRT_PLUGIN_PATH} && length $ENV{PJRT_PLUGIN_PATH}) {
        my $sep = $^O eq 'MSWin32' ? qr/;/ : qr/:/;
        push @dirs, grep { length $_ } split $sep, $ENV{PJRT_PLUGIN_PATH};
    }
    push @dirs, '/usr/local/lib/pjrt', '/usr/lib/pjrt', '/opt/pjrt/lib';
    return @dirs;
}

sub cflags {
    my ($class) = @_;
    if (defined $ENV{ALIEN_PJRT_INCLUDE_DIR} && length $ENV{ALIEN_PJRT_INCLUDE_DIR}) {
        my $dir = $ENV{ALIEN_PJRT_INCLUDE_DIR};
        return _quote_inc($dir)
            if -f File::Spec->catfile($dir, 'pjrt_c_api.h');
        my $sub = File::Spec->catdir($dir, 'xla', 'pjrt', 'c');
        return _quote_inc($sub)
            if -f File::Spec->catfile($sub, 'pjrt_c_api.h');
        croak("ALIEN_PJRT_INCLUDE_DIR='$dir' does not contain pjrt_c_api.h");
    }
    if ($class->install_type eq 'share') {
        my $inc = File::Spec->catdir($class->dist_dir, 'include');
        return _quote_inc($inc);
    }
    return $class->SUPER::cflags;
}

sub plugin_path {
    my ($class, $backend) = @_;
    $backend = 'auto' if !defined $backend || $backend eq '';

    if (defined $ENV{ALIEN_PJRT_PLUGIN_PATH} && length $ENV{ALIEN_PJRT_PLUGIN_PATH}) {
        my $override = $ENV{ALIEN_PJRT_PLUGIN_PATH};
        croak("ALIEN_PJRT_PLUGIN_PATH='$override' does not exist")
            unless -f $override;
        return $override if $backend eq 'auto';
        my @matched = _infer_backends($override);
        return $override if grep { $_ eq $backend } @matched;
    }

    if ($backend eq 'auto') {
        for my $b (@AUTO_ORDER) {
            my $p = $class->_find_in_dirs($b);
            return $p if defined $p;
        }
        return undef;
    }

    return undef unless exists $CANDIDATE_STEMS{$backend};
    return $class->_find_in_dirs($backend);
}

sub _find_in_dirs {
    my ($class, $backend) = @_;
    my $ext   = _plugin_ext();
    my $stems = $CANDIDATE_STEMS{$backend} or return undef;
    for my $dir (_search_dirs()) {
        for my $stem (@{$stems}) {
            my $cand = File::Spec->catfile($dir, $stem . $ext);
            return $cand if -f $cand;
        }
    }
    return undef;
}

sub list_plugins {
    my ($class) = @_;
    my %found;
    for my $b (@AUTO_ORDER) {
        my $p = $class->_find_in_dirs($b);
        $found{$b} = $p if defined $p;
    }
    if (defined $ENV{ALIEN_PJRT_PLUGIN_PATH} && length $ENV{ALIEN_PJRT_PLUGIN_PATH}) {
        my $override = $ENV{ALIEN_PJRT_PLUGIN_PATH};
        croak("ALIEN_PJRT_PLUGIN_PATH='$override' does not exist")
            unless -f $override;
        my @matched = _infer_backends($override);
        if (@matched) {
            for my $b (@matched) {
                $found{$b} = $override;
            }
        }
        else {
            $found{custom} = $override;
        }
    }
    return \%found;
}

sub Inline {
    my ($class, $lang) = @_;
    return unless defined $lang && $lang =~ /\A(?:C|CPP|Pdlpp)\z/;
    return {
        AUTO_INCLUDE => '#include "pjrt_c_api.h"',
        INC          => $class->cflags,
        LIBS         => $class->libs,
    };
}

1;

__END__

=head1 NAME

Alien::PJRT - Locate or stage the OpenXLA PJRT C API header and discover PJRT plugins

=head1 SYNOPSIS

    use Alien::PJRT;

    my $cflags = Alien::PJRT->cflags;
    my $libs   = Alien::PJRT->libs;
    my $cpu_so = Alien::PJRT->plugin_path('cpu');
    my $all    = Alien::PJRT->list_plugins;

=head1 DESCRIPTION

C<Alien::PJRT> provides the OpenXLA PJRT C API header (C<pjrt_c_api.h>) and
runtime plugin discovery for CPU, CUDA, ROCm, Metal, and TPU PJRT shared
libraries without requiring a Python runtime or compiling OpenXLA from source.

=head1 METHODS

=head2 cflags

=for ref

Returns compiler C<-I> flags for C<pjrt_c_api.h>, honoring
C<ALIEN_PJRT_INCLUDE_DIR> at runtime if set.

=head2 libs

=for ref

Returns linker flags needed for dynamic loading (C<-ldl> when required on
POSIX, empty on Windows/macOS/glibc 2.34+).

=head2 plugin_path

=for ref

Resolves a PJRT plugin shared library path for C<'cpu'>, C<'cuda'>, C<'rocm'>,
C<'metal'>, C<'tpu'>, or C<'auto'>.

=head2 list_plugins

=for ref

Returns a hashref mapping discovered backend names to plugin file paths.

=head2 Inline

=for ref

Returns C<Inline::C> / C<Inline::Pdlpp> configuration hashref for C<pjrt_c_api.h>.

=head1 AUTHOR

C.J. Collier E<lt>cjac@google.comE<gt>

=head1 LICENSE

This Perl wrapper is free software; you can redistribute it and/or modify it
under the same terms as Perl itself. The vendored C<pjrt_c_api.h> header is
from OpenXLA and licensed under the Apache License, Version 2.0 (see C<NOTICE>).

=cut
