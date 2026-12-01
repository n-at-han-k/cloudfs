# frozen_string_literal: true

module E2E
  # Named locks, shared by every scenario in the process.
  #
  # The map itself is guarded, because two threads reaching an unseen name at
  # the same time would otherwise each build their own Mutex and neither would
  # exclude the other.
  @mutexes = {}
  @mutexes_guard = Mutex.new

  def self.mutex(name, &block)
    (@mutexes_guard.synchronize { @mutexes[name] ||= Mutex.new }).synchronize(&block)
  end
end
