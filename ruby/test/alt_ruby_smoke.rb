expected_version = ARGV.fetch(0)
abort "Expected Ruby #{expected_version}, got #{RUBY_VERSION}" unless RUBY_VERSION.start_with?("#{expected_version}.")

without_rubyinstaller = ARGV[1] == '--without-rubyinstaller'
if without_rubyinstaller
  RubyInstaller.send(:remove_const, :Runtime) if defined?(RubyInstaller::Runtime)
  require 'fiddle'
  Fiddle.singleton_class.prepend(Module.new do
    def dlopen(library)
      $openstudio_dll_preloaded = true if File.basename(library).casecmp?('openstudiolib.dll')
      super
    end
  end)
end

require 'openstudio'
raise 'OpenStudio DLL was not preloaded' if without_rubyinstaller && !$openstudio_dll_preloaded
wrapper = $LOADED_FEATURES.find { |feature| File.basename(feature) == 'openstudio.rb' }
binding_name = /darwin/.match?(RUBY_PLATFORM) ? 'openstudio.bundle' : 'openstudio.so'
expected_binding = File.expand_path(File.join(File.dirname(wrapper), expected_version, binding_name))
unless $LOADED_FEATURES.any? { |feature| File.expand_path(feature) == expected_binding }
  raise "Expected OpenStudio binding at #{expected_binding}"
end

model = OpenStudio::Model::Model.new
raise 'Could not create an OpenStudio model' unless model.getSpaces.size == 0
