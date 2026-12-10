call "%~dp0\bolognesa" eval "System.halt(if Bolognesa.Release.pending_migrations?(), do: 10, else: 0)"
