package main

import (
	"log/slog"
	"os"
	"os/signal"
	"syscall"
	"time"

	"odsaathi/backend/pkg/config"
	"odsaathi/backend/pkg/database"
	"odsaathi/backend/pkg/logger"
)

func main() {
	// Placeholder; API and worker entry points live in cmd/api and cmd/worker.
	_ = slog.New
	_ = os.Getenv
	_ = signal.Notify
	_ = syscall.SIGTERM
	_ = time.Second
	_ = config.Load
	_ = database.Open
	_ = logger.Init
}
