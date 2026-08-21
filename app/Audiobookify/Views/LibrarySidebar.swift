import SwiftUI

/// The list of finished audiobooks, plus the way to make another.
struct LibrarySidebar: View {
    @Bindable var model: ConversionModel

    var body: some View {
        List(selection: $model.selected) {
            Section {
                Button {
                    model.showNewConversion()
                } label: {
                    Label("Make an audiobook", systemImage: "plus.circle.fill")
                        .font(.body.weight(.medium))
                }
                .buttonStyle(.plain)
                .padding(.vertical, 2)
            }

            // Three separate sections, because "being made" and "waiting to
            // be made" are different things to the reader. Lumping a queued
            // book under "Making now" reads as a stalled conversion.
            if !model.activeJobs.isEmpty {
                Section("Making now") {
                    ForEach(model.activeJobs) { job in
                        JobRow(job: job) { model.stop(job) }
                    }
                }
            }

            if !model.waitingJobs.isEmpty {
                Section("Waiting") {
                    ForEach(Array(model.waitingJobs.enumerated()),
                            id: \.element.id) { index, job in
                        JobRow(job: job, placeInLine: index + 1) {
                            model.stop(job)
                        }
                    }
                }
            }

            if !model.finishedJobs.isEmpty {
                Section {
                    ForEach(model.finishedJobs) { job in
                        JobRow(job: job) { model.stop(job) }
                    }
                } header: {
                    HStack {
                        Text("Just finished")
                        Spacer()
                        Button("Clear") { model.clearFinishedJobs() }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                }
            }

            Section("My audiobooks") {
                if model.library.isEmpty {
                    Text("Nothing here yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.library) { book in
                        LibraryRow(book: book).tag(book)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Audiobooks")
    }
}

private struct LibraryRow: View {
    let book: SidecarEvent.Library.Book

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: book.isSingleFile ? "book.closed.fill" : "folder.fill")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .lineLimit(1)
                Text(LibraryFormat.summary(book))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
