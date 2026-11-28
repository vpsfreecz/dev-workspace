# frozen_string_literal: true

module DevClusters
  # The services guest receives one fixed bundle through SSH stdin. This path
  # is persistent; runtime/container credentials continue to use /run.
  module WebuiCredentials
    DIRECTORY = '/var/lib/vpsadmin-devcluster-webui-credentials'.freeze
    NAMES = %w[oauth-client-id oauth-client-secret session-secret].freeze
    RECORD = /\A[0-9a-f]{64}\n\z/
    BYTES = 65 * NAMES.length

    class Error < StandardError; end

    def self.bundle(directory, uid: Process.euid)
      stat = File.lstat(directory)
      unless stat.directory? && stat.uid == uid && (stat.mode & 0o7777) == 0o700 &&
             Dir.children(directory).sort == NAMES.sort
        raise Error, 'incomplete or unsafe React WebUI credential directory'
      end

      NAMES.map do |name|
        path = File.join(directory, name)
        stat = File.lstat(path)
        unless stat.file? && stat.uid == uid && (stat.mode & 0o7777) == 0o600 && stat.size == 65
          raise Error, 'incomplete or unsafe React WebUI credential file'
        end
        value = File.binread(path)
        raise Error, 'invalid React WebUI credential content' unless RECORD.match?(value)

        value
      end
    rescue Errno::ENOENT, Errno::ENOTDIR
      raise Error, 'incomplete React WebUI credential bundle'
    end

    def self.receive(input, directory: DIRECTORY, uid: Process.euid)
      data = input.read(BYTES + 1)&.b
      unless data && data.bytesize == BYTES && /\A(?:[0-9a-f]{64}\n){3}\z/.match?(data)
        raise Error, 'incomplete or invalid React WebUI credential stream'
      end

      staging = directory + '.pending'
      if File.exist?(staging) || File.symlink?(staging)
        raise Error, 'pending React WebUI credential bundle requires reconciliation'
      end
      if File.exist?(directory) || File.symlink?(directory)
        raise Error, 'conflicting React WebUI credential bundle' unless bundle(directory, uid:).join == data

        return
      end

      # The provider serializes deliveries for this services guest. Leave any
      # incomplete staging data for the operation owner after an interrupted
      # publication; never overwrite or remove an ambiguous existing bundle.
      Dir.mkdir(staging, 0o700)
      NAMES.each_with_index do |name, index|
        File.open(File.join(staging, name), File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
          file.write(data.byteslice(index * 65, 65))
          file.flush
          file.fsync
        end
      end
      bundle(staging, uid:)
      raise Error, 'React WebUI credential destination appeared during delivery' if File.exist?(directory) || File.symlink?(directory)

      File.rename(staging, directory)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    raise DevClusters::WebuiCredentials::Error, 'React WebUI credential receiver requires root' unless Process.euid.zero?

    case ARGV
    when []
      DevClusters::WebuiCredentials.receive($stdin)
    when ['--check']
      DevClusters::WebuiCredentials.bundle(DevClusters::WebuiCredentials::DIRECTORY)
    else
      raise DevClusters::WebuiCredentials::Error, 'unsupported React WebUI credential receiver arguments'
    end
  rescue DevClusters::WebuiCredentials::Error, SystemCallError, IOError
    # Never include credential bytes or exception paths in remote output.
    warn 'React WebUI credential delivery or validation failed; retain the bundle and reconcile the operation'
    exit 1
  end
end
