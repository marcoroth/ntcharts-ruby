# frozen_string_literal: true

require "mkmf"

extension_name = "ntcharts"

def detect_platform
  cpu = RbConfig::CONFIG["host_cpu"]
  os = RbConfig::CONFIG["host_os"]

  arch = case cpu
         when /aarch64|arm64/ then "arm64"
         when /x86_64|amd64/ then "amd64"
         when /arm/ then "arm"
         when /i[3-6]86/ then "386"
         else cpu
         end

  goos = case os
         when /darwin/ then "darwin"
         when /mswin|mingw/ then "windows"
         else "linux"
         end

  "#{goos}_#{arch}"
end

platform = detect_platform
go_lib_dir = File.expand_path("../../go/build/#{platform}", __dir__)

puts "Looking for Go library in: #{go_lib_dir}"

unless File.exist?(File.join(go_lib_dir, "libntcharts.a"))
  abort <<~ERROR
    Could not find libntcharts.a for platform #{platform}

    Please build the Go archive first:
      cd go && go build -buildmode=c-archive -o build/#{platform}/libntcharts.a .

    Or run:
      bundle exec rake go:build
  ERROR
end

go_lib_path = File.join(go_lib_dir, "libntcharts.a")

$LDFLAGS << " -L#{go_lib_dir}"
$INCFLAGS << " -I#{go_lib_dir}"

case RbConfig::CONFIG["host_os"]
when /darwin/
  # Development and preview Rubies (RUBY_PATCHLEVEL == -1) define `ruby_abi_version` in every
  # extension and refuse to load one that does not export it, so keep it visible when present.
  # Checked before the export list is added, since mkmf's checks link with $LDFLAGS.
  ruby_dln_check_abi = checking_for("ruby_abi_version") do
    try_compile(<<~C)
      #include <ruby.h>
      #ifndef RUBY_DLN_CHECK_ABI
      #error ruby_abi_version is not defined for this Ruby
      #endif
    C
  end

  $LDFLAGS << " -Wl,-load_hidden,#{go_lib_path}"
  $LDFLAGS << " -Wl,-exported_symbol,_Init_ntcharts"
  $LDFLAGS << " -Wl,-exported_symbol,_ruby_abi_version" if ruby_dln_check_abi
  $LDFLAGS << " -framework CoreFoundation -framework Security -framework SystemConfiguration"
  $LDFLAGS << " -lresolv"
when /linux/
  $LOCAL_LIBS << " #{go_lib_path}"
  $LDFLAGS << " -Wl,--exclude-libs,ALL"
  $LDFLAGS << " -lpthread -lm -ldl"
  $LDFLAGS << " -lresolv" if find_library("resolv", "res_query")
end

$srcs = [
  "extension.c",
  "sparkline.c",
  "barchart.c",
  "linechart.c",
  "wavelinechart.c",
  "streamlinechart.c",
  "timeserieslinechart.c",
  "style.c",
]

create_makefile("#{extension_name}/#{extension_name}")
