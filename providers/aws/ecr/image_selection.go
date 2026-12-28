package ecr

import (
	"context"
	"slices"
	"strings"

	"github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/services/containerregistry/driver"
)

var _ driver.ImageSelector = (*Mock)(nil)

const (
	tagStatusTagged   = "TAGGED"
	tagStatusUntagged = "UNTAGGED"
)

// SelectImages returns the images ids name. An id that matches no image refuses
// the whole request, as DescribeImages does. Without ids it returns every image
// with the tag status; ECR does not combine the two.
func (m *Mock) SelectImages(ctx context.Context, repository string, ids []driver.ImageID, tagStatus string) ([]driver.ImageDetail, error) {
	images, err := m.ListImages(ctx, repository)
	if err != nil {
		return nil, err
	}

	if len(ids) == 0 {
		return filterByTagStatus(images, tagStatus), nil
	}

	for _, id := range ids {
		if !slices.ContainsFunc(images, func(d driver.ImageDetail) bool { return matchesImageID(&d, id) }) {
			ref := id.Digest
			if ref == "" {
				ref = id.Tag
			}

			return nil, errors.NewReasonf(errors.NotFound, excImageNotFound,
				"The image with imageId %s does not exist within the repository", ref)
		}
	}

	return slices.DeleteFunc(images, func(d driver.ImageDetail) bool {
		return !slices.ContainsFunc(ids, func(id driver.ImageID) bool { return matchesImageID(&d, id) })
	}), nil
}

func matchesImageID(d *driver.ImageDetail, id driver.ImageID) bool {
	return id.Digest != "" && id.Digest == d.Digest || id.Tag != "" && slices.Contains(d.Tags, id.Tag)
}

// filterByTagStatus keeps the images with a tag status. An empty value or ANY
// passes every image.
func filterByTagStatus(images []driver.ImageDetail, tagStatus string) []driver.ImageDetail {
	want := strings.ToUpper(tagStatus)
	if want != tagStatusTagged && want != tagStatusUntagged {
		return images
	}

	return slices.DeleteFunc(images, func(d driver.ImageDetail) bool {
		tagged := slices.ContainsFunc(d.Tags, func(tag string) bool { return tag != "" })

		return tagged != (want == tagStatusTagged)
	})
}
