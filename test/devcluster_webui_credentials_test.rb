require 'minitest/autorun'
require 'stringio'
require 'tmpdir'
require_relative '../dev-clusters/vpsadmin/lib/webui_credentials'

class DevclusterWebuiCredentialsTest < Minitest::Test
  Credentials = DevClusters::WebuiCredentials
  DATA = %w[a b c].map { |char| char * 64 + "\n" }.join.freeze

  def with_bundle
    Dir.mktmpdir('webui-credentials') { |parent| yield File.join(parent, 'credentials') }
  end

  def receive(directory, data = DATA)
    Credentials.receive(StringIO.new(data), directory:)
  end

  def test_complete_bundle_is_private_and_identical_retry_preserves_files
    with_bundle do |directory|
      receive(directory)
      assert_equal(DATA, Credentials.bundle(directory).join)
      paths = [directory] + Credentials::NAMES.map { |name| File.join(directory, name) }
      before = paths.map { |path| File.stat(path) }
      assert_equal([0o700, 0o600, 0o600, 0o600], before.map { |stat| stat.mode & 0o7777 })
      assert(before.all? { |stat| stat.uid == Process.euid })
      receive(directory)
      assert_equal(before.map(&:ino), paths.map { |path| File.stat(path).ino })
      refute(File.exist?(directory + '.pending'))
    end
  end

  def test_interrupted_malformed_and_extra_input_never_publish
    invalid_encoding = DATA.sub('a', "\xff".b).force_encoding(Encoding::UTF_8)
    ['', DATA[0...-1], DATA + "\n", DATA.sub('a', 'A'), DATA.sub("\n", "\r"), invalid_encoding].each do |data|
      with_bundle do |directory|
        assert_raises(Credentials::Error) { receive(directory, data) }
        refute(File.exist?(directory))
        refute(File.exist?(directory + '.pending'))
      end
    end
  end

  def test_conflict_never_rotates_an_existing_complete_bundle
    with_bundle do |directory|
      receive(directory)
      assert_raises(Credentials::Error) { receive(directory, DATA.sub('a', 'd')) }
      assert_equal(DATA, Credentials.bundle(directory).join)
    end
  end

  def test_incomplete_or_ambiguous_existing_bundle_is_retained
    %w[missing extra mode link owner].each do |fault|
      with_bundle do |directory|
        receive(directory)
        path = File.join(directory, Credentials::NAMES.first)
        case fault
        when 'missing' then File.unlink(path)
        when 'extra' then File.write(File.join(directory, 'unexpected'), 'retained')
        when 'mode' then File.chmod(0o644, path)
        when 'link'
          File.rename(path, path + '.original')
          File.symlink(path + '.original', path)
        end
        before = Dir.children(directory).sort.map { |name| [name, File.lstat(File.join(directory, name)).ino] }
        uid = fault == 'owner' ? Process.euid + 1 : Process.euid
        assert_raises(Credentials::Error) { Credentials.receive(StringIO.new(DATA), directory:, uid:) }
        assert_equal(before, Dir.children(directory).sort.map { |name| [name, File.lstat(File.join(directory, name)).ino] })
      end
    end
  end

  def test_interrupted_publication_is_not_removed_or_adopted
    with_bundle do |directory|
      staging = directory + '.pending'
      Dir.mkdir(staging, 0o700)
      partial = File.join(staging, 'oauth-client-id')
      File.write(partial, 'incomplete', perm: 0o600)
      assert_raises(Credentials::Error) { receive(directory) }
      assert_equal('incomplete', File.read(partial))
      refute(File.exist?(directory))
    end
  end

  def test_guest_start_validation_refuses_missing_or_incomplete_credentials
    with_bundle do |directory|
      assert_raises(Credentials::Error) { Credentials.bundle(directory) }
      receive(directory)
      File.unlink(File.join(directory, 'session-secret'))
      assert_raises(Credentials::Error) { Credentials.bundle(directory) }
    end
  end
end
