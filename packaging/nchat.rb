class Nchat < Formula
  desc "Terminal-based Telegram, WhatsApp, and Signal client"
  homepage "https://github.com/asemarafa/nchat"
  url "https://github.com/asemarafa/nchat.git", branch: "feature/command-bar"
  formula_dir = File.exist?(__FILE__) ? File.dirname(File.realpath(__FILE__)) : __dir__
  version_file = File.expand_path("../lib/common/src/version.h", formula_dir)
  version File.exist?(version_file) ? File.read(version_file)[/NCHAT_VERSION "([^"]+)"/, 1] : "5.19.10"
  license "AGPL-3.0-or-later"

  head "https://github.com/asemarafa/nchat.git", branch: "master"

  depends_on "ccache" => :build
  depends_on "cmake" => :build
  depends_on "go" => :build
  depends_on "gperf" => :build
  depends_on "pkg-config" => :build
  depends_on "protobuf" => :build
  depends_on "rust" => :build
  depends_on "libmagic"
  depends_on "ncurses"
  depends_on "openssl@3"
  depends_on "readline"
  depends_on "sqlite"

  def install
    require "etc"
    user_config = "#{Etc.getpwuid(Process.uid).dir}/.config/ccache/ccache.conf"
    ENV["CCACHE_CONFIGPATH"] = user_config if File.exist?(user_config)
    ENV["CCACHE_DIR"] = "#{HOMEBREW_CACHE}/ccache"
    ENV["CCACHE_BASEDIR"] = "/private/tmp"
    ENV["CCACHE_NOHASHDIR"] = "true"
    ENV["CCACHE_SLOPPINESS"] = "time_macros,include_file_mtime,include_file_ctime"
    ENV["CCACHE_IGNOREOPTIONS"] = "-ffile-prefix-map=*,-fdebug-prefix-map=*,-fmacro-prefix-map=*"

    compiler_ver = Utils.safe_popen_read(ENV.cxx || "clang++", "-v", err: :out).lines.first&.strip
    compiler_check = [compiler_ver, ENV.fetch("HOMEBREW_MACOSX_DEPLOYMENT_TARGET", nil)].compact.join("|")
    ENV["CCACHE_COMPILERCHECK"] = "string:#{compiler_check}" unless compiler_check.empty?

    libsignal_cache = HOMEBREW_CACHE/"nchat-libsignal"/Hardware::CPU.arch.to_s
    libsignal_build = buildpath/"build/lib/sgchat/go/libsignal"
    cached_lib = libsignal_cache/"libsignal_ffi.a"
    cached_ver = libsignal_cache/"libsignal_ffi.version"
    if cached_lib.size? && cached_ver.exist?
      libsignal_build.mkpath
      cp cached_lib, libsignal_build/"libsignal_ffi.a"
      cp cached_ver, libsignal_build/"libsignal_ffi.version"
    end

    args = std_cmake_args + %W[
      -DCMAKE_C_COMPILER_LAUNCHER=#{Formula["ccache"].opt_bin}/ccache
      -DCMAKE_CXX_COMPILER_LAUNCHER=#{Formula["ccache"].opt_bin}/ccache
      -DCCACHE_PROGRAM=OFF
      -DHAS_SIGNAL=ON
      -DDOWNLOAD_LIBSIGNAL=OFF
      -DNCURSES_ROOT_DIR=#{Formula["ncurses"].opt_prefix}
      -DOPENSSL_ROOT_DIR=#{Formula["openssl@3"].opt_prefix}
      -DSQLITE_ROOT_DIR=#{Formula["sqlite"].opt_prefix}
      -DREADLINE_ROOT_DIR=#{Formula["readline"].opt_prefix}
      -DCMAKE_INSTALL_MANDIR=#{man}
    ]

    system "cmake", "-S", ".", "-B", "build", *args

    built_lib = libsignal_build/"libsignal_ffi.a"
    built_ver = libsignal_build/"libsignal_ffi.version"
    if built_lib.size? && built_ver.exist? &&
       (!cached_lib.size? || !cached_ver.exist? ||
        cached_ver.read.strip != built_ver.read.strip)
      libsignal_cache.mkpath
      tmp_lib = libsignal_cache/"libsignal_ffi.a.tmp.#{Process.pid}"
      tmp_ver = libsignal_cache/"libsignal_ffi.version.tmp.#{Process.pid}"
      cp built_lib, tmp_lib
      cp built_ver, tmp_ver
      tmp_lib.rename(cached_lib)
      tmp_ver.rename(cached_ver)
    end

    system "cmake", "--build", "build"
    system "cmake", "--install", "build"
  end

  test do
    assert_match "nchat", shell_output("#{bin}/nchat --version")
  end
end
