########################################################################################################################
#  OpenStudio(R), Copyright (c) Alliance for Energy Innovation, LLC.
#  See also https://openstudio.net/license
########################################################################################################################

ruby_version = RUBY_VERSION.split('.')[0, 2].join('.')
binding_name = /darwin/.match?(RUBY_PLATFORM) ? 'openstudio.bundle' : 'openstudio.so'
versioned_binding = File.join(__dir__, ruby_version, binding_name)
legacy_binding = File.join(__dir__, binding_name)
binding_path = if File.file?(versioned_binding)
                 versioned_binding
               elsif File.file?(legacy_binding)
                 legacy_binding
               else
                 raise LoadError, "No OpenStudio bindings installed for Ruby #{ruby_version}"
               end

original_path = ENV['PATH']
dll_handle = nil
if /mswin/.match(RUBY_PLATFORM) or /mingw/.match(RUBY_PLATFORM)
  require 'pathname'
  cur_location = Pathname.new(__dir__)
  build_type = cur_location.basename.to_s
  versioned_dll_dir = Pathname.new(File.dirname(binding_path))
  versioned = binding_path == versioned_binding
  build_config = %w[Debug Release RelWithDebInfo MinSizeRel RelWithDebugInfo RelMinSize].include?(build_type)
  versioned_build_dir = cur_location.parent.basename.to_s.casecmp?('ruby') &&
                        cur_location.parent.parent.basename.to_s.casecmp?('Products')
  if versioned && versioned_dll_dir.join('openstudiolib.dll').file?
    dll_dirs = [versioned_dll_dir]
  elsif build_config && (!versioned || versioned_build_dir)
    dll_dirs = [cur_location.parent.parent.join(build_type), cur_location.parent.parent]
  elsif !versioned && cur_location.parent.basename.to_s.casecmp?('Products')
    dll_dirs = [cur_location.parent]
  elsif versioned
    dll_dirs = [versioned_dll_dir]
  else
    dll_dirs = ['bin', 'lib'].map { |p| cur_location.join('..', p) }.select(&:exist?)
  end

  dll_path = dll_dirs.map { |dir| dir.join('openstudiolib.dll') }.find(&:file?)
  raise LoadError, "No matching openstudiolib.dll found for Ruby #{ruby_version}" if versioned && !dll_path

  if defined?(RubyInstaller::Runtime)
    search_dirs = versioned ? [dll_path.dirname] : dll_dirs
    search_dirs.select(&:exist?).each { |dir| RubyInstaller::Runtime.add_dll_directory(dir) }
  elsif dll_path
    require 'fiddle'
    dll_handle = Fiddle.dlopen(dll_path.to_s)
  end
else
  # Do something here for Mac OSX environments
  ENV['PATH'] = "#{__dir__}:#{original_path}"
end

begin
  require binding_path
ensure
  dll_handle.close if dll_handle
  ENV['PATH'] = original_path
end

# add this directory to Ruby load path
$:.unshift(__dir__)
