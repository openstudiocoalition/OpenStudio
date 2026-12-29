require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'

wrapper, version = ARGV
binding_name = /darwin/.match?(RUBY_PLATFORM) ? 'openstudio.bundle' : 'openstudio.so'
Dir.mktmpdir('openstudio-loader') do |dir|
  FileUtils.cp(wrapper, File.join(dir, 'openstudio.rb'))

  _, error, status = Open3.capture3(RbConfig.ruby, '-I', dir, '-e', "require 'openstudio'")
  unless !status.success? && error.include?("No OpenStudio bindings installed for Ruby #{version}")
    raise "Missing version was not rejected: #{error}"
  end

  legacy_binding = File.join(dir, binding_name)
  File.write(legacy_binding, '')
  legacy_check = <<~'RUBY'
    if ARGV[3] == 'mac'
      Object.send(:remove_const, :RUBY_PLATFORM)
      RUBY_PLATFORM = 'arm64-darwin'
    end
    Object.send(:remove_const, :RUBY_VERSION)
    RUBY_VERSION = ARGV.fetch(2)
    module Kernel
      alias_method :require_before_loader_test, :require
      def require(path)
        if File.basename(path) == ARGV.fetch(1)
          puts File.expand_path(path)
          true
        else
          require_before_loader_test(path)
        end
      end
    end
    load ARGV.fetch(0)
  RUBY
  ['3.2.0', "#{version}.0"].uniq.each do |ruby_version|
    output, error, status = Open3.capture3(RbConfig.ruby, '-e', legacy_check, File.join(dir, 'openstudio.rb'), binding_name, ruby_version)
    unless status.success? && output.strip == File.expand_path(legacy_binding)
      raise "Ruby #{ruby_version} legacy binding was not selected: #{error}\n#{output}"
    end
  end

  if /mswin|mingw/.match?(RUBY_PLATFORM)
    FileUtils.mkdir_p(File.join(dir, version))
    File.write(File.join(dir, version, 'openstudio.so'), '')
    _, error, status = Open3.capture3(RbConfig.ruby, '-I', dir, '-e', "require 'openstudio'")
    unless !status.success? && error.include?("No matching openstudiolib.dll found for Ruby #{version}")
      raise "Missing DLL was not rejected: #{error}"
    end

    windows_check = <<~'RUBY'
      if ARGV.fetch(1) == 'runtime'
        unless defined?(RubyInstaller::Runtime)
          module RubyInstaller; module Runtime; end; end
        end
        RubyInstaller::Runtime.define_singleton_method(:add_dll_directory) do |path|
          puts File.expand_path(File.join(path, 'openstudiolib.dll'))
        end
      else
        RubyInstaller.send(:remove_const, :Runtime) if defined?(RubyInstaller::Runtime)
        require 'fiddle'
        Fiddle.define_singleton_method(:dlopen) do |path|
          puts File.expand_path(path)
          Object.new.tap { |handle| def handle.close; end }
        end
      end
      module Kernel
        alias_method :require_before_loader_test, :require
        def require(path)
          raise LoadError, 'unexpected Fiddle dependency' if path == 'fiddle' && ARGV.fetch(1) == 'runtime'
          File.basename(path) == 'openstudio.so' ? true : require_before_loader_test(path)
        end
      end
      load ARGV.fetch(0)
    RUBY
    [
      [%w[install Release], %w[Release], true, false],
      [%w[Products Ruby], %w[Products], true, false],
      [%w[Products ruby Release], %w[Products], false, false],
      [%w[Products ruby RelWithDebInfo], %w[Products], false, false],
      [%w[Products ruby Release], %w[Products Release], false, true]
    ].each do |wrapper_parts, fallback_parts, adjacent, competing|
      Dir.mktmpdir('openstudio-windows-loader') do |root|
        wrapper_dir = File.join(root, *wrapper_parts)
        binding_dir = File.join(wrapper_dir, version)
        fallback_dir = File.join(root, *fallback_parts)
        FileUtils.mkdir_p([binding_dir, fallback_dir])
        FileUtils.cp(wrapper, File.join(wrapper_dir, 'openstudio.rb'))
        File.write(File.join(binding_dir, 'openstudio.so'), '')
        fallback_dll = File.join(fallback_dir, 'openstudiolib.dll')
        File.write(fallback_dll, '')
        File.write(File.join(root, 'Products', 'openstudiolib.dll'), '') if competing
        adjacent_dll = File.join(binding_dir, 'openstudiolib.dll')
        File.write(adjacent_dll, '') if adjacent
        expected = adjacent ? adjacent_dll : fallback_dll

        %w[runtime no-runtime].each do |mode|
          output, error, status = Open3.capture3(RbConfig.ruby, '-e', windows_check, File.join(wrapper_dir, 'openstudio.rb'), mode)
          unless status.success? && output.strip == File.expand_path(expected)
            raise "Incorrect DLL selected for #{wrapper_dir} (#{mode}): #{error}\n#{output}"
          end
        end

        if adjacent
          File.delete(adjacent_dll)
          %w[runtime no-runtime].each do |mode|
            _, error, status = Open3.capture3(RbConfig.ruby, '-e', windows_check, File.join(wrapper_dir, 'openstudio.rb'), mode)
            unless !status.success? && error.include?("No matching openstudiolib.dll found for Ruby #{version}")
              raise "Unrelated DLL was not rejected for #{wrapper_dir} (#{mode}): #{error}"
            end
          end
        end
      end
    end
  end

  Dir.mktmpdir('openstudio-mac-loader') do |dir|
    FileUtils.cp(wrapper, File.join(dir, 'openstudio.rb'))
    legacy_binding = File.join(dir, 'openstudio.bundle')
    File.write(legacy_binding, '')

    [version, '9.7'].uniq.each do |binding_version|
      ruby_version = "#{binding_version}.0"
      versioned_binding = File.join(dir, binding_version, 'openstudio.bundle')
      FileUtils.mkdir_p(File.dirname(versioned_binding))
      File.write(versioned_binding, '')
      output, error, status = Open3.capture3(RbConfig.ruby, '-e', legacy_check,
                                             File.join(dir, 'openstudio.rb'), 'openstudio.bundle', ruby_version, 'mac')
      unless status.success? && output.strip == File.expand_path(versioned_binding)
        raise "macOS Ruby #{ruby_version} binding was not selected: #{error}\n#{output}"
      end

      File.delete(versioned_binding)
      output, error, status = Open3.capture3(RbConfig.ruby, '-e', legacy_check,
                                             File.join(dir, 'openstudio.rb'), 'openstudio.bundle', ruby_version, 'mac')
      unless status.success? && output.strip == File.expand_path(legacy_binding)
        raise "macOS Ruby #{ruby_version} legacy binding was not selected: #{error}\n#{output}"
      end
    end

    File.delete(legacy_binding)
    ruby_version = "#{version}.0"
    _, error, status = Open3.capture3(RbConfig.ruby, '-e', legacy_check,
                                      File.join(dir, 'openstudio.rb'), 'openstudio.bundle', ruby_version, 'mac')
    unless !status.success? && error.include?("No OpenStudio bindings installed for Ruby #{version}")
      raise "Missing macOS Ruby #{version} binding was not rejected: #{error}"
    end
  end
end
