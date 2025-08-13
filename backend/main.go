package main

import (
	"database/sql"
	"encoding/json"
	"log"
	"net/http"
	"os"
	"time"

	"github.com/joho/godotenv"
	_ "github.com/mattn/go-sqlite3"
)

type list struct {
	ID    int    `json:"id"`
	Items []item `json:"items"`
	Name  string `json:"name"`
}

type item struct {
	ID      int    `json:"id"`
	Checked bool   `json:"checked"`
	Text    string `json:"text"`
}

// func logMiddleware(next http.Handler) http.Handler {
// 	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
// 		log.Printf("Request: %s %s", r.Method, r.URL.Path)
// 		next.ServeHTTP(w, r)
// 	})
// }

func authMiddleware(secret string) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			time.Sleep(2 * time.Second)
			log.Printf("Auth: %s", r.Header.Get("Authorization"))
			if r.Header.Get("Authorization") != secret {
				log.Printf("Unauthorized access attempt to %s %s", r.Method, r.URL.Path)
				w.WriteHeader(http.StatusUnauthorized)
				return
			}
			next.ServeHTTP(w, r)
		})
	}
}

func main() {
	err := godotenv.Load()
	if err != nil {
		log.Fatal("Error loading .env file")
	}
	db, err := sql.Open("sqlite3", "file:main.db?_foreign_keys=on")
	if err != nil {
		log.Fatal(err)
	}
	defer db.Close()

	apiSecret, found := os.LookupEnv("API_SECRET")
	if !found {
		log.Fatal("API_SECRET not set")
	}
	router := http.NewServeMux()
	router.HandleFunc("GET /list", getListHandler(db))
	err = http.ListenAndServe(":8080", authMiddleware(apiSecret)(router))
	if err != nil {
		log.Fatal(err)
	}
}

func getListHandler(db *sql.DB) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		rows, error := db.Query("SELECT i.id, i.checked, i.text, l.name, l.id FROM list l JOIN list_item i on i.list_id = l.id WHERE l.id = 1")
		if error != nil {
			w.WriteHeader(http.StatusInternalServerError)
			return
		}
		defer rows.Close()
		items := []item{}
		var name string
		var listID int
		for rows.Next() {
			item := item{}
			if err := rows.Scan(&item.ID, &item.Checked, &item.Text, &name, &listID); err != nil {
				log.Fatal(err)
			}
			items = append(items, item)

		}

		myList := list{
			ID:    listID,
			Name:  name,
			Items: items,
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		json.NewEncoder(w).Encode(myList)
	}
}
