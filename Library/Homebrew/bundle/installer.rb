# typed: true # rubocop:todo Sorbet/StrictSigil
# frozen_string_literal: true

require "bundle/dsl"
require "bundle/formula_installer"
require "bundle/cask_installer"
require "bundle/mac_app_store_installer"
require "bundle/vscode_extension_installer"
require "bundle/go_installer"
require "bundle/flatpak_installer"
require "bundle/tap_installer"
require "bundle/skipper"

module Homebrew
  module Bundle
    module Installer
      def self.install!(entries, global: false, file: nil, no_lock: false, no_upgrade: false, verbose: false,
                        force: false, quiet: false)
        success = 0
        failure = 0


        entries_info = entries.each do |entry|
          next if Homebrew::Bundle::Skipper.skip? entry

          name = entry.name
          args = [name]
          options = {}
          verb = "Installing"
          type = entry.type
          cls = case type
          when :brew
            options = entry.options
            verb = "Upgrading" if Homebrew::Bundle::FormulaInstaller.formula_upgradable?(name)
            Homebrew::Bundle::FormulaInstaller
          when :cask
            options = entry.options
            verb = "Upgrading" if Homebrew::Bundle::CaskInstaller.cask_upgradable?(name)
            Homebrew::Bundle::CaskInstaller
          when :mas
            args << entry.options[:id]
            Homebrew::Bundle::MacAppStoreInstaller
          when :vscode
            Homebrew::Bundle::VscodeExtensionInstaller
          when :go
            Homebrew::Bundle::GoInstaller
          when :flatpak
            options = entry.options
            Homebrew::Bundle::FlatpakInstaller
          when :tap
            verb = "Tapping"
            options = entry.options
            Homebrew::Bundle::TapInstaller
          end
          next if cls.nil?

          [verb, args, options, cls]
        end

        # Fetch all formulae and casks first in parallel with a single call to `brew fetch` and passing all their names as arguments so that they can be downloaded in parallel.
        fetch_formulae_and_casks(entries.map(&:name), verbose:)

        entries_info.each do |verb, args, options, cls|
          name = cls.name

          preinstall = if cls.preinstall!(*args, **options, no_upgrade:, verbose:)
            puts Formatter.success("#{verb} #{name}")
            true
          else
            puts "Using #{name}" unless quiet
            false
          end

          if cls.install!(*args, **options,
                         preinstall:, no_upgrade:, verbose:, force:)
            success += 1
          else
            $stderr.puts Formatter.error("#{verb} #{name} has failed!")
            failure += 1
          end
        end

        unless failure.zero?
          dependency = Homebrew::Bundle::Dsl.pluralize_dependency(failure)
          $stderr.puts Formatter.error "`brew bundle` failed! #{failure} Brewfile #{dependency} failed to install"
          return false
        end

        unless quiet
          dependency = Homebrew::Bundle::Dsl.pluralize_dependency(success)
          puts Formatter.success "`brew bundle` complete! #{success} Brewfile #{dependency} now installed."
        end

        true
      end

      def self.fetch_formulae_and_casks(names, verbose:)
        # shell out to `brew fetch` with all the names as arguments so that they can be downloaded in parallel.
        # use Bundle.brew
        if !Bundle.brew("fetch", *names, verbose:)
          puts "Failed to fetch #{names.join(", ")}"
        end
      end
    end
  end
end
